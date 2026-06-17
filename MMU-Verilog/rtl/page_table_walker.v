// =============================================================================
// Module  : page_table_walker (PTW)
// Project : Memory Management Unit (MMU) Design using Verilog HDL
// Author  : VLSI Design Project
// Description:
//   Hardware Page Table Walker implementing RISC-V Sv32 two-level page table
//   traversal. On a TLB miss, the PTW reads Level-1 and Level-2 Page Table
//   Entries (PTEs) from a BRAM-backed page table memory.
//
//   Sv32 Page Table Walk:
//     PA_L1 = (satp.PPN << 12) + VPN[1] * 4
//     PA_L2 = (L1_PTE.PPN << 12) + VPN[0] * 4
//     Final PPN = L2_PTE.PPN
//
//   PTE Format (32-bit, Sv32):
//     [31:10] PPN[19:0]
//     [9:8]   RSW (reserved for software)
//     [7]     D  — Dirty
//     [6]     A  — Accessed
//     [5]     G  — Global
//     [4]     U  — User
//     [3]     X  — Execute
//     [2]     W  — Write
//     [1]     R  — Read
//     [0]     V  — Valid
//
//   BRAM Interface:
//     - Word-addressed, 32-bit wide
//     - Read latency: 1 clock cycle (registered output)
//     - mem_addr = byte_addr >> 2 (word address)
//
//   State Machine:
//     IDLE → L1_FETCH → L1_WAIT → L1_CHECK →
//            L2_FETCH → L2_WAIT → L2_CHECK →
//            DONE (or FAULT)
// =============================================================================

`timescale 1ns/1ps

module page_table_walker #(
    parameter VPN_WIDTH  = 20,  // Virtual Page Number width
    parameter PPN_WIDTH  = 20,  // Physical Page Number width
    parameter PA_WIDTH   = 32,  // Physical Address width
    parameter MEM_DEPTH  = 4096 // Number of 32-bit words in BRAM (page table)
) (
    input  wire                   clk,
    input  wire                   rst_n,

    // -------------------------------------------------------------------------
    // PTW Request Interface (from MMU top on TLB miss)
    // -------------------------------------------------------------------------
    input  wire                   ptw_req,        // 1 = start page table walk
    input  wire [VPN_WIDTH-1:0]   ptw_vpn,        // VPN to translate
    input  wire [21:0]            satp_ppn,        // Page table base PPN from satp CSR
                                                   // (Sv32 satp.PPN = 22 bits)

    // -------------------------------------------------------------------------
    // PTW Response Interface (to MMU top / TLB refill)
    // -------------------------------------------------------------------------
    output reg                    ptw_done,        // 1 = translation complete
    output reg                    ptw_fault,       // 1 = page fault during walk
    output reg  [PPN_WIDTH-1:0]   ptw_ppn,         // Translated PPN
    output reg                    ptw_r,           // Read permission from PTE
    output reg                    ptw_w,           // Write permission
    output reg                    ptw_x,           // Execute permission
    output reg                    ptw_u,           // User-accessible
    output reg                    ptw_g,           // Global mapping
    output reg  [1:0]             ptw_fault_type,  // 00=load, 01=store, 10=fetch page fault

    // -------------------------------------------------------------------------
    // BRAM Memory Interface (page table storage)
    // -------------------------------------------------------------------------
    output reg  [$clog2(MEM_DEPTH)-1:0] mem_addr,  // Word address to read
    output reg                          mem_en,     // Read enable
    input  wire [31:0]                  mem_rdata   // 32-bit PTE data from BRAM
);

    // =========================================================================
    // State Machine Encoding
    // =========================================================================
    localparam [2:0]
        S_IDLE      = 3'd0,  // Waiting for request
        S_L1_FETCH  = 3'd1,  // Issue L1 PTE address to BRAM
        S_L1_WAIT   = 3'd2,  // Wait 1 cycle for BRAM read latency
        S_L1_CHECK  = 3'd3,  // Check L1 PTE validity and type
        S_L2_FETCH  = 3'd4,  // Issue L2 PTE address to BRAM
        S_L2_WAIT   = 3'd5,  // Wait 1 cycle for BRAM read latency
        S_L2_CHECK  = 3'd6,  // Check L2 PTE → extract PPN
        S_DONE      = 3'd7;  // Walk complete

    // =========================================================================
    // Internal registers
    // =========================================================================
    reg [2:0]            state, next_state;
    reg [VPN_WIDTH-1:0]  vpn_reg;         // Latched VPN
    reg [21:0]           satp_ppn_reg;    // Latched satp PPN
    reg [31:0]           l1_pte;          // Captured L1 PTE
    reg [31:0]           l2_pte;          // Captured L2 PTE

    // VPN decomposition (Sv32):
    //   VPN[1] = vpn_reg[19:10]  (10 bits) → L1 index
    //   VPN[0] = vpn_reg[9:0]   (10 bits) → L2 index
    wire [9:0] vpn1 = vpn_reg[19:10];
    wire [9:0] vpn0 = vpn_reg[9:0];

    // PTE field extraction
    wire pte_v = mem_rdata[0];
    wire pte_r = mem_rdata[1];
    wire pte_w = mem_rdata[2];
    wire pte_x = mem_rdata[3];
    wire pte_u = mem_rdata[4];
    wire pte_g = mem_rdata[5];
    wire pte_a = mem_rdata[6];
    wire pte_d = mem_rdata[7];
    wire [19:0] pte_ppn = mem_rdata[31:12];

    // Leaf PTE check: R or X must be set (otherwise it's a pointer to next level)
    wire is_leaf = pte_r | pte_x;

    // =========================================================================
    // BRAM Memory (simulated page table)
    // 4096 × 32-bit words = 16 KB page table region
    // =========================================================================
    reg [31:0] page_table_mem [0:MEM_DEPTH-1];
    reg [31:0] bram_out;

    // Initialize page table with some pre-defined mappings for simulation
    integer init_i;
    initial begin
        // Clear all entries
        for (init_i = 0; init_i < MEM_DEPTH; init_i = init_i + 1)
            page_table_mem[init_i] = 32'h0;

        // =================================================================
        // Pre-loaded Page Table Entries for Simulation
        // satp.PPN = 0x001 → L1 table at physical address 0x1000 (word addr 0x400)
        //
        // L1 Table (word base = satp_ppn << 10 = 0x001 << 10 = 0x400)
        //   L1[0] = PTE pointing to L2 table at PPN=0x002
        //   L1[1] = PTE pointing to L2 table at PPN=0x003
        //
        // L2 Table for L1[0] (PPN=0x002, word base = 0x002 << 10 = 0x800)
        //   L2[0]: VPN0=0 → PPN=0x100, R=1,W=1,X=0,U=1,V=1
        //   L2[1]: VPN0=1 → PPN=0x101, R=1,W=0,X=1,U=1,V=1 (code page)
        //   L2[2]: VPN0=2 → PPN=0x102, R=1,W=1,X=0,U=0,V=1 (supervisor page)
        //
        // L2 Table for L1[1] (PPN=0x003, word base = 0x003 << 10 = 0xC00)
        //   L2[0]: VPN0=0 → PPN=0x200, R=1,W=1,X=0,U=1,V=1
        // =================================================================

        // ---------------------------------------------------------------
        // L1 table entries (word base = satp_ppn<<10 = 0x001<<10 = 0x400 = 1024)
        // PTE format expected by RTL: [31:12]=PPN, [7:0]={D,A,G,U,X,W,R,V}
        // ---------------------------------------------------------------
        // L1[0] → pointer to L2 at PPN=0x002 (not a leaf: R=0, X=0)
        //   PTE = {PPN=0x00002, 12'h001} = 0x00002001
        page_table_mem[1024 + 0] = 32'h00002001;
        // L1[1] → pointer to L2 at PPN=0x003
        //   PTE = 0x00003001
        page_table_mem[1024 + 1] = 32'h00003001;

        // ---------------------------------------------------------------
        // L2 table for VPN1=0  (PPN=0x002 → word base 0x002<<10 = 2048)
        // ---------------------------------------------------------------
        // L2[0]: PPN=0x100, R=1,W=1,X=0,U=1,V=1  → user data page
        //   flags[7:0] = D=0,A=0,G=0,U=1,X=0,W=1,R=1,V=1 = 8'h17
        page_table_mem[2048 + 0] = 32'h00100017;
        // L2[1]: PPN=0x101, R=1,W=0,X=1,U=1,V=1  → user code page
        //   flags = D=0,A=0,G=0,U=1,X=1,W=0,R=1,V=1 = 8'h1B
        page_table_mem[2048 + 1] = 32'h0010101B;
        // L2[2]: PPN=0x102, R=1,W=1,X=0,U=0,V=1  → supervisor data page
        //   flags = D=0,A=0,G=0,U=0,X=0,W=1,R=1,V=1 = 8'h07
        page_table_mem[2048 + 2] = 32'h00102007;
        // L2[3]: V=0  → invalid page (generates page fault)
        page_table_mem[2048 + 3] = 32'h00000000;

        // ---------------------------------------------------------------
        // L2 table for VPN1=1  (PPN=0x003 → word base 0x003<<10 = 3072)
        // ---------------------------------------------------------------
        // L2[0]: PPN=0x200, R=1,W=1,X=0,U=1,V=1  → user data page
        page_table_mem[3072 + 0] = 32'h00200017;
    end

    // BRAM read (1-cycle latency, registered)
    always @(posedge clk) begin
        if (mem_en)
            bram_out <= page_table_mem[mem_addr];
    end

    // BRAM output mux (registered output)
    assign mem_rdata = bram_out;

    // =========================================================================
    // State Register
    // =========================================================================
    always @(posedge clk) begin
        if (!rst_n)
            state <= S_IDLE;
        else
            state <= next_state;
    end

    // =========================================================================
    // Latch VPN and satp on request
    // =========================================================================
    always @(posedge clk) begin
        if (!rst_n) begin
            vpn_reg      <= {VPN_WIDTH{1'b0}};
            satp_ppn_reg <= 22'b0;
        end else if (ptw_req && state == S_IDLE) begin
            vpn_reg      <= ptw_vpn;
            satp_ppn_reg <= satp_ppn;
        end
    end

    // =========================================================================
    // Latch PTE values after the BRAM output has settled
    // =========================================================================
    // Timeline: S_L1_FETCH → mem_en/mem_addr set (via NBA)
    //           S_L1_WAIT  → BRAM reads, bram_out updated in NBA of this cycle
    //           S_L1_CHECK → bram_out is now stable; capture here so S_L2_FETCH
    //                        can use the freshly latched l1_pte.
    // Same logic applies for L2.
    always @(posedge clk) begin
        if (!rst_n) begin
            l1_pte <= 32'h0;
            l2_pte <= 32'h0;
        end else begin
            if (state == S_L1_CHECK)
                l1_pte <= bram_out;   // bram_out settled after WAIT-cycle NBA
            if (state == S_L2_CHECK)
                l2_pte <= bram_out;   // bram_out settled after WAIT-cycle NBA
        end
    end

    // =========================================================================
    // Next State Logic (combinational)
    // =========================================================================
    // NOTE: In S_L1_CHECK and S_L2_CHECK we read bram_out directly because
    // bram_out was updated in the NBA region of the preceding WAIT cycle;
    // l1_pte/l2_pte are captured (via NBA) in CHECK itself and are therefore
    // only available for use starting from the NEXT state onward.
    always @(*) begin
        next_state = state;

        case (state)
            S_IDLE: begin
                if (ptw_req)
                    next_state = S_L1_FETCH;
            end

            S_L1_FETCH: begin
                // L1 address issued to BRAM; wait one cycle for read
                next_state = S_L1_WAIT;
            end

            S_L1_WAIT: begin
                // BRAM latches data into bram_out (NBA of this cycle)
                next_state = S_L1_CHECK;
            end

            S_L1_CHECK: begin
                // bram_out now carries the L1 PTE — use it directly
                if (!bram_out[0]) begin
                    // V=0 → Page fault at L1
                    next_state = S_DONE;
                end else if (bram_out[1] | bram_out[3]) begin
                    // Leaf at L1 (superpage) — simplified: treat as fault
                    next_state = S_DONE;
                end else begin
                    // Pointer PTE → proceed to L2
                    next_state = S_L2_FETCH;
                end
            end

            S_L2_FETCH: begin
                next_state = S_L2_WAIT;
            end

            S_L2_WAIT: begin
                // BRAM latches L2 PTE into bram_out
                next_state = S_L2_CHECK;
            end

            S_L2_CHECK: begin
                // bram_out carries the L2 PTE
                next_state = S_DONE;
            end

            S_DONE: begin
                next_state = S_IDLE;
            end

            default: next_state = S_IDLE;
        endcase
    end

    // =========================================================================
    // Output Logic (registered)
    // =========================================================================
    always @(posedge clk) begin
        if (!rst_n) begin
            ptw_done       <= 1'b0;
            ptw_fault      <= 1'b0;
            ptw_ppn        <= {PPN_WIDTH{1'b0}};
            ptw_r          <= 1'b0;
            ptw_w          <= 1'b0;
            ptw_x          <= 1'b0;
            ptw_u          <= 1'b0;
            ptw_g          <= 1'b0;
            ptw_fault_type <= 2'b00;
            mem_addr       <= {$clog2(MEM_DEPTH){1'b0}};
            mem_en         <= 1'b0;
        end else begin
            // Default: deassert pulses
            ptw_done  <= 1'b0;
            ptw_fault <= 1'b0;
            mem_en    <= 1'b0;

            case (state)
                // -----------------------------------------------------------
                // Issue L1 PTE read address
                // Word addr = (satp_ppn[9:0] << 10) | vpn1
                // -----------------------------------------------------------
                S_L1_FETCH: begin
                    mem_addr <= {satp_ppn_reg[9:0], vpn1};  // 10+10 = 20 bits
                    mem_en   <= 1'b1;
                end

                // -----------------------------------------------------------
                // Issue L2 PTE read address using l1_pte captured in WAIT→
                // Actually l1_pte is captured here (S_L1_CHECK) via NBA, so
                // we CANNOT use it in S_L2_FETCH yet; we must forward bram_out.
                // l1_pte will be valid starting from S_L2_FETCH onward.
                // -----------------------------------------------------------
                S_L2_FETCH: begin
                    // l1_pte captured in S_L1_CHECK's NBA — valid now
                    mem_addr <= {l1_pte[21:12], vpn0}; // PPN lower 10 bits
                    mem_en   <= 1'b1;
                end

                // -----------------------------------------------------------
                // L1 Check: bram_out has the fresh L1 PTE (settled in WAIT)
                // Capture l1_pte here (via NBA) for use in S_L2_FETCH.
                // Also raise fault if L1 V=0.
                // -----------------------------------------------------------
                S_L1_CHECK: begin
                    if (!bram_out[0]) begin
                        ptw_done       <= 1'b1;
                        ptw_fault      <= 1'b1;
                        ptw_fault_type <= 2'b00;
                    end
                    // l1_pte <= bram_out is handled by the dedicated latch block
                end

                // -----------------------------------------------------------
                // L2 Check: bram_out has the fresh L2 PTE
                // Extract PPN and permission bits.
                // -----------------------------------------------------------
                S_L2_CHECK: begin
                    if (!bram_out[0]) begin
                        // V=0 → Page fault
                        ptw_done       <= 1'b1;
                        ptw_fault      <= 1'b1;
                        ptw_fault_type <= 2'b00;
                    end else if (!(bram_out[1] | bram_out[3])) begin
                        // Not a leaf PTE at L2 → misconfig fault
                        ptw_done       <= 1'b1;
                        ptw_fault      <= 1'b1;
                        ptw_fault_type <= 2'b00;
                    end else begin
                        // Valid leaf PTE → extract fields from bram_out
                        ptw_done  <= 1'b1;
                        ptw_fault <= 1'b0;
                        ptw_ppn   <= bram_out[31:12];  // PPN[19:0]
                        ptw_r     <= bram_out[1];
                        ptw_w     <= bram_out[2];
                        ptw_x     <= bram_out[3];
                        ptw_u     <= bram_out[4];
                        ptw_g     <= bram_out[5];
                    end
                end

                default: ; // No output action
            endcase
        end
    end

endmodule
