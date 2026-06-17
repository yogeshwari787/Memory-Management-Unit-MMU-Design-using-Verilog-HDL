// =============================================================================
// Module  : mmu_top
// Project : Memory Management Unit (MMU) Design using Verilog HDL
// Author  : VLSI Design Project
// Description:
//   Top-level MMU integrating:
//     1. TLB (2-way set-associative, 16 sets, LRU, ASID)
//     2. Page Table Walker (Sv32, BRAM-backed)
//     3. Permission Checker (R/W/X, User/Supervisor)
//
//   Translation flow:
//     IDLE:  CPU presents VA → TLB lookup
//     HIT:   Permission check → deliver PA (2-cycle latency)
//     MISS:  Start PTW → wait for done → refill TLB → permission check → PA
//     FAULT: Assert exception output, stall pipeline
//
//   Interface:
//     - Single-request pipeline: one translation at a time
//     - mmu_valid output goes high when PA is ready
//     - mmu_busy stays high during PTW
//
//   32-bit Physical Address:
//     PA[31:12] = PPN[19:0]
//     PA[11:0]  = VA[11:0] (page offset, unchanged)
// =============================================================================

`timescale 1ns/1ps

module mmu_top #(
    parameter NUM_SETS   = 16,
    parameter WAYS       = 2,
    parameter VPN_WIDTH  = 20,
    parameter PPN_WIDTH  = 20,
    parameter ASID_WIDTH = 9,
    parameter MEM_DEPTH  = 4096
) (
    input  wire         clk,
    input  wire         rst_n,

    // -------------------------------------------------------------------------
    // CPU Request Interface
    // -------------------------------------------------------------------------
    input  wire [31:0]  cpu_vaddr,       // 32-bit Virtual Address from CPU
    input  wire [1:0]   cpu_access_type, // 00=Load, 01=Store, 10=Fetch
    input  wire         cpu_priv_mode,   // 0=User, 1=Supervisor
    input  wire [ASID_WIDTH-1:0] cpu_asid, // Current ASID (from satp CSR)
    input  wire [21:0]  cpu_satp_ppn,   // Page table base PPN (from satp CSR)
    input  wire         cpu_req,         // 1 = new translation request

    // -------------------------------------------------------------------------
    // CPU Response Interface
    // -------------------------------------------------------------------------
    output reg  [31:0]  cpu_paddr,       // 32-bit Physical Address output
    output reg          mmu_valid,       // 1 = translation complete and valid
    output reg          mmu_busy,        // 1 = PTW in progress (stall CPU)
    output reg          mmu_page_fault,  // 1 = page fault exception
    output reg          mmu_access_fault,// 1 = access/permission fault

    // -------------------------------------------------------------------------
    // SFENCE.VMA Interface (from CPU CSR write)
    // -------------------------------------------------------------------------
    input  wire         sfence_vma,       // SFENCE.VMA instruction
    input  wire         sfence_asid_en,   // Flush specific ASID
    input  wire [ASID_WIDTH-1:0] sfence_asid_val,
    input  wire         sfence_va_en,     // Flush specific VA
    input  wire [VPN_WIDTH-1:0]  sfence_va_val
);

    // =========================================================================
    // Internal wires — TLB interface
    // =========================================================================
    wire [VPN_WIDTH-1:0] req_vpn    = cpu_vaddr[31:12]; // VA[31:12]
    wire [11:0]          req_offset = cpu_vaddr[11:0];  // VA[11:0]

    wire        tlb_hit;
    wire [PPN_WIDTH-1:0] hit_ppn;
    wire        hit_r, hit_w, hit_x, hit_u, hit_g;

    reg         tlb_lookup_en;

    // TLB refill signals (driven from PTW)
    reg         tlb_refill_en;
    reg [VPN_WIDTH-1:0]  tlb_refill_vpn;
    reg [ASID_WIDTH-1:0] tlb_refill_asid;
    reg [PPN_WIDTH-1:0]  tlb_refill_ppn;
    reg         tlb_refill_r, tlb_refill_w, tlb_refill_x;
    reg         tlb_refill_u, tlb_refill_g;

    // =========================================================================
    // Internal wires — PTW interface
    // =========================================================================
    reg         ptw_req;
    reg [VPN_WIDTH-1:0]  ptw_vpn;

    wire        ptw_done;
    wire        ptw_fault;
    wire [PPN_WIDTH-1:0] ptw_ppn;
    wire        ptw_r, ptw_w, ptw_x, ptw_u, ptw_g;

    // BRAM wires (internal to PTW)
    wire [$clog2(MEM_DEPTH)-1:0] mem_addr;
    wire        mem_en;
    wire [31:0] mem_rdata;

    // =========================================================================
    // Internal wires — Permission Checker
    // =========================================================================
    reg         perm_pte_v, perm_pte_r, perm_pte_w;
    reg         perm_pte_x, perm_pte_u;

    wire        perm_ok;
    wire        perm_page_fault;
    wire        perm_access_fault;

    // =========================================================================
    // Top-level FSM
    // =========================================================================
    localparam [2:0]
        S_IDLE       = 3'd0,  // Waiting for request
        S_TLB_LOOKUP = 3'd1,  // TLB lookup in progress
        S_TLB_HIT    = 3'd2,  // TLB hit → check permissions
        S_PTW_START  = 3'd3,  // Start PTW on TLB miss
        S_PTW_WAIT   = 3'd4,  // Waiting for PTW to complete
        S_PTW_REFILL = 3'd5,  // Refill TLB from PTW result
        S_PERM_CHECK = 3'd6,  // Permission check
        S_DONE       = 3'd7;  // Output PA or fault

    reg [2:0]  state;
    reg [31:0] latched_va;
    reg [1:0]  latched_access;
    reg        latched_priv;
    reg [ASID_WIDTH-1:0] latched_asid;
    reg [PPN_WIDTH-1:0]  result_ppn;
    reg        result_r, result_w, result_x, result_u;

    // =========================================================================
    // TLB instantiation
    // =========================================================================
    tlb #(
        .NUM_SETS  (NUM_SETS),
        .WAYS      (WAYS),
        .VPN_WIDTH (VPN_WIDTH),
        .PPN_WIDTH (PPN_WIDTH),
        .ASID_WIDTH(ASID_WIDTH)
    ) u_tlb (
        .clk            (clk),
        .rst_n          (rst_n),
        .lookup_vpn     (req_vpn),
        .lookup_asid    (cpu_asid),
        .lookup_en      (tlb_lookup_en),
        .tlb_hit        (tlb_hit),
        .hit_ppn        (hit_ppn),
        .hit_r          (hit_r),
        .hit_w          (hit_w),
        .hit_x          (hit_x),
        .hit_u          (hit_u),
        .hit_g          (hit_g),
        .refill_en      (tlb_refill_en),
        .refill_vpn     (tlb_refill_vpn),
        .refill_asid    (tlb_refill_asid),
        .refill_ppn     (tlb_refill_ppn),
        .refill_r       (tlb_refill_r),
        .refill_w       (tlb_refill_w),
        .refill_x       (tlb_refill_x),
        .refill_u       (tlb_refill_u),
        .refill_g       (tlb_refill_g),
        .flush_all      (sfence_vma && !sfence_asid_en && !sfence_va_en),
        .flush_asid     (sfence_vma && sfence_asid_en),
        .flush_asid_val (sfence_asid_val),
        .flush_va       (sfence_vma && sfence_va_en),
        .flush_va_val   (sfence_va_val)
    );

    // =========================================================================
    // Page Table Walker instantiation
    // =========================================================================
    page_table_walker #(
        .VPN_WIDTH (VPN_WIDTH),
        .PPN_WIDTH (PPN_WIDTH),
        .MEM_DEPTH (MEM_DEPTH)
    ) u_ptw (
        .clk            (clk),
        .rst_n          (rst_n),
        .ptw_req        (ptw_req),
        .ptw_vpn        (ptw_vpn),
        .satp_ppn       (cpu_satp_ppn),
        .ptw_done       (ptw_done),
        .ptw_fault      (ptw_fault),
        .ptw_ppn        (ptw_ppn),
        .ptw_r          (ptw_r),
        .ptw_w          (ptw_w),
        .ptw_x          (ptw_x),
        .ptw_u          (ptw_u),
        .ptw_g          (ptw_g),
        .ptw_fault_type (),       // Not used at top level in this version
        .mem_addr       (mem_addr),
        .mem_en         (mem_en),
        .mem_rdata      (mem_rdata)
    );

    // =========================================================================
    // Permission Checker instantiation
    // =========================================================================
    permission_checker u_perm (
        .pte_v         (perm_pte_v),
        .pte_r         (perm_pte_r),
        .pte_w         (perm_pte_w),
        .pte_x         (perm_pte_x),
        .pte_u         (perm_pte_u),
        .access_type   (latched_access),
        .priv_mode     (latched_priv),
        .permission_ok (perm_ok),
        .page_fault    (perm_page_fault),
        .access_fault  (perm_access_fault)
    );

    // Permission checker inputs are driven from result registers
    always @(*) begin
        perm_pte_v = 1'b1; // We only check after valid PTE confirmed
        perm_pte_r = result_r;
        perm_pte_w = result_w;
        perm_pte_x = result_x;
        perm_pte_u = result_u;
    end

    // =========================================================================
    // Main FSM
    // =========================================================================
    always @(posedge clk) begin
        if (!rst_n) begin
            state             <= S_IDLE;
            mmu_valid         <= 1'b0;
            mmu_busy          <= 1'b0;
            mmu_page_fault    <= 1'b0;
            mmu_access_fault  <= 1'b0;
            cpu_paddr         <= 32'h0;
            tlb_lookup_en     <= 1'b0;
            ptw_req           <= 1'b0;
            tlb_refill_en     <= 1'b0;
            latched_va        <= 32'h0;
            latched_access    <= 2'b00;
            latched_priv      <= 1'b0;
            latched_asid      <= {ASID_WIDTH{1'b0}};
            result_ppn        <= {PPN_WIDTH{1'b0}};
        end else begin
            // Default deassert
            mmu_valid        <= 1'b0;
            mmu_page_fault   <= 1'b0;
            mmu_access_fault <= 1'b0;
            tlb_lookup_en    <= 1'b0;
            ptw_req          <= 1'b0;
            tlb_refill_en    <= 1'b0;

            case (state)
                // -----------------------------------------------------------
                S_IDLE: begin
                    mmu_busy <= 1'b0;
                    if (cpu_req) begin
                        // Latch request
                        latched_va     <= cpu_vaddr;
                        latched_access <= cpu_access_type;
                        latched_priv   <= cpu_priv_mode;
                        latched_asid   <= cpu_asid;
                        tlb_lookup_en  <= 1'b1;
                        state          <= S_TLB_LOOKUP;
                    end
                end

                // -----------------------------------------------------------
                S_TLB_LOOKUP: begin
                    // TLB hit/miss known combinatorially in same cycle
                    tlb_lookup_en <= 1'b1;
                    if (tlb_hit) begin
                        result_ppn <= hit_ppn;
                        result_r   <= hit_r;
                        result_w   <= hit_w;
                        result_x   <= hit_x;
                        result_u   <= hit_u;
                        state      <= S_PERM_CHECK;
                    end else begin
                        // TLB miss → start PTW
                        mmu_busy <= 1'b1;
                        ptw_req  <= 1'b1;
                        ptw_vpn  <= latched_va[31:12];
                        state    <= S_PTW_WAIT;
                    end
                end

                // -----------------------------------------------------------
                S_PTW_WAIT: begin
                    mmu_busy <= 1'b1;
                    if (ptw_done) begin
                        if (ptw_fault) begin
                            mmu_page_fault <= 1'b1;
                            mmu_busy       <= 1'b0;
                            state          <= S_IDLE;
                        end else begin
                            // Refill TLB
                            tlb_refill_en   <= 1'b1;
                            tlb_refill_vpn  <= latched_va[31:12];
                            tlb_refill_asid <= latched_asid;
                            tlb_refill_ppn  <= ptw_ppn;
                            tlb_refill_r    <= ptw_r;
                            tlb_refill_w    <= ptw_w;
                            tlb_refill_x    <= ptw_x;
                            tlb_refill_u    <= ptw_u;
                            tlb_refill_g    <= ptw_g;
                            result_ppn      <= ptw_ppn;
                            result_r        <= ptw_r;
                            result_w        <= ptw_w;
                            result_x        <= ptw_x;
                            result_u        <= ptw_u;
                            state           <= S_PERM_CHECK;
                        end
                    end
                end

                // -----------------------------------------------------------
                S_PERM_CHECK: begin
                    // perm_ok and perm_*_fault are combinational
                    if (perm_ok) begin
                        cpu_paddr <= {result_ppn, latched_va[11:0]};
                        mmu_valid <= 1'b1;
                    end else if (perm_page_fault) begin
                        mmu_page_fault <= 1'b1;
                    end else begin
                        mmu_access_fault <= 1'b1;
                    end
                    mmu_busy <= 1'b0;
                    state    <= S_IDLE;
                end

                default: state <= S_IDLE;
            endcase
        end
    end

endmodule
