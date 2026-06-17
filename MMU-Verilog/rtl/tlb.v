// =============================================================================
// Module  : tlb
// Project : Memory Management Unit (MMU) Design using Verilog HDL
// Author  : VLSI Design Project
// Description:
//   2-Way Set-Associative Translation Lookaside Buffer (TLB)
//   - 16 Sets × 2 Ways = 32 total TLB entries
//   - Tag: VPN[19:0] + ASID[8:0] (29-bit combined tag)
//   - Data: PPN[19:0] + permission bits (R,W,X,U,G) = 25 bits
//   - LRU replacement policy (1-bit per set via lru_controller)
//   - SFENCE.VMA flush: flush all, flush by ASID, flush by VA
//   - Fully synchronous write, combinational hit/miss detection
//
//   Sv32 Address Breakdown (32-bit VA):
//     VA[31:22] = VPN[1]  (10 bits) — used for L1 lookup
//     VA[21:12] = VPN[0]  (10 bits) — used for L2 lookup
//     VA[11:0]  = Offset  (12 bits)
//     Full VPN = VA[31:12] = 20 bits
//
//   Set Index = VPN[3:0] (lower 4 bits of VPN → 16 sets)
//   Tag       = VPN[19:4] + ASID[8:0] (16 + 9 = 25 bits)
// =============================================================================

`timescale 1ns/1ps

module tlb #(
    parameter NUM_SETS  = 16,   // Number of sets (must be power of 2)
    parameter WAYS      = 2,    // Number of ways (fixed at 2 for LRU)
    parameter VPN_WIDTH = 20,   // Virtual Page Number width (VA[31:12])
    parameter PPN_WIDTH = 20,   // Physical Page Number width (PA[31:12])
    parameter ASID_WIDTH = 9    // Address Space ID width
) (
    input  wire                   clk,
    input  wire                   rst_n,          // Active-low synchronous reset

    // -------------------------------------------------------------------------
    // Lookup port (driven every cycle by MMU top)
    // -------------------------------------------------------------------------
    input  wire [VPN_WIDTH-1:0]   lookup_vpn,     // VPN to look up
    input  wire [ASID_WIDTH-1:0]  lookup_asid,    // Current ASID
    input  wire                   lookup_en,       // Enable lookup this cycle

    output reg                    tlb_hit,         // 1 = TLB hit
    output reg  [PPN_WIDTH-1:0]   hit_ppn,         // PPN on hit
    output reg                    hit_r,           // Read permission
    output reg                    hit_w,           // Write permission
    output reg                    hit_x,           // Execute permission
    output reg                    hit_u,           // User-accessible
    output reg                    hit_g,           // Global mapping

    // -------------------------------------------------------------------------
    // Refill port (driven by PTW after successful page table walk)
    // -------------------------------------------------------------------------
    input  wire                   refill_en,       // 1 = write new entry into TLB
    input  wire [VPN_WIDTH-1:0]   refill_vpn,      // VPN to install
    input  wire [ASID_WIDTH-1:0]  refill_asid,     // ASID for new entry
    input  wire [PPN_WIDTH-1:0]   refill_ppn,      // Physical page number
    input  wire                   refill_r,        // Read permission
    input  wire                   refill_w,        // Write permission
    input  wire                   refill_x,        // Execute permission
    input  wire                   refill_u,        // User accessible
    input  wire                   refill_g,        // Global mapping

    // -------------------------------------------------------------------------
    // SFENCE.VMA flush interface
    // -------------------------------------------------------------------------
    input  wire                   flush_all,       // Flush entire TLB
    input  wire                   flush_asid,      // Flush entries matching flush_asid_val
    input  wire [ASID_WIDTH-1:0]  flush_asid_val,  // ASID to flush
    input  wire                   flush_va,        // Flush entries matching flush_va_val
    input  wire [VPN_WIDTH-1:0]   flush_va_val     // VPN to flush
);

    // =========================================================================
    // Local parameters
    // =========================================================================
    localparam SET_BITS = $clog2(NUM_SETS);          // 4 bits for 16 sets
    localparam TAG_BITS = VPN_WIDTH - SET_BITS;      // 16 bits of tag from VPN
    localparam COMBINED_TAG = TAG_BITS + ASID_WIDTH; // 16 + 9 = 25 bits total tag

    // =========================================================================
    // TLB Storage Arrays (for each way)
    // =========================================================================
    // Way 0
    reg                    valid_w0  [0:NUM_SETS-1];
    reg [TAG_BITS-1:0]     tag_vpn_w0[0:NUM_SETS-1]; // Upper bits of VPN
    reg [ASID_WIDTH-1:0]   tag_asid_w0[0:NUM_SETS-1];
    reg [PPN_WIDTH-1:0]    ppn_w0    [0:NUM_SETS-1];
    reg                    r_w0      [0:NUM_SETS-1];
    reg                    w_w0      [0:NUM_SETS-1];
    reg                    x_w0      [0:NUM_SETS-1];
    reg                    u_w0      [0:NUM_SETS-1];
    reg                    g_w0      [0:NUM_SETS-1];

    // Way 1
    reg                    valid_w1  [0:NUM_SETS-1];
    reg [TAG_BITS-1:0]     tag_vpn_w1[0:NUM_SETS-1];
    reg [ASID_WIDTH-1:0]   tag_asid_w1[0:NUM_SETS-1];
    reg [PPN_WIDTH-1:0]    ppn_w1    [0:NUM_SETS-1];
    reg                    r_w1      [0:NUM_SETS-1];
    reg                    w_w1      [0:NUM_SETS-1];
    reg                    x_w1      [0:NUM_SETS-1];
    reg                    u_w1      [0:NUM_SETS-1];
    reg                    g_w1      [0:NUM_SETS-1];

    // =========================================================================
    // Internal signals
    // =========================================================================
    wire [SET_BITS-1:0]  lookup_set;    // Set index from lookup VPN
    wire [TAG_BITS-1:0]  lookup_tag;    // Tag bits from lookup VPN

    wire [SET_BITS-1:0]  refill_set;    // Set index from refill VPN
    wire [TAG_BITS-1:0]  refill_tag;    // Tag bits from refill VPN

    wire                 hit_w0;        // Way 0 hit signal
    wire                 hit_w1;        // Way 1 hit signal

    wire                 lru_way;       // LRU way to replace (from lru_controller)

    // LRU controller interface
    reg                  lru_update_en;
    reg  [SET_BITS-1:0]  lru_set_idx;
    reg                  lru_accessed_way;

    // =========================================================================
    // Set/Tag extraction
    // =========================================================================
    assign lookup_set = lookup_vpn[SET_BITS-1:0];         // VPN[3:0] → set
    assign lookup_tag = lookup_vpn[VPN_WIDTH-1:SET_BITS]; // VPN[19:4] → tag

    assign refill_set = refill_vpn[SET_BITS-1:0];
    assign refill_tag = refill_vpn[VPN_WIDTH-1:SET_BITS];

    // =========================================================================
    // TLB Hit Detection (combinational)
    // Way hit = valid AND tag_vpn matches AND (tag_asid matches OR global)
    // =========================================================================
    assign hit_w0 = valid_w0[lookup_set] &&
                    (tag_vpn_w0[lookup_set]  == lookup_tag) &&
                    (tag_asid_w0[lookup_set] == lookup_asid || g_w0[lookup_set]);

    assign hit_w1 = valid_w1[lookup_set] &&
                    (tag_vpn_w1[lookup_set]  == lookup_tag) &&
                    (tag_asid_w1[lookup_set] == lookup_asid || g_w1[lookup_set]);

    // =========================================================================
    // Lookup result (combinational)
    // =========================================================================
    always @(*) begin
        tlb_hit  = 1'b0;
        hit_ppn  = {PPN_WIDTH{1'b0}};
        hit_r    = 1'b0;
        hit_w    = 1'b0;
        hit_x    = 1'b0;
        hit_u    = 1'b0;
        hit_g    = 1'b0;

        lru_update_en    = 1'b0;
        lru_set_idx      = {SET_BITS{1'b0}};
        lru_accessed_way = 1'b0;

        if (lookup_en) begin
            if (hit_w0) begin
                tlb_hit          = 1'b1;
                hit_ppn          = ppn_w0[lookup_set];
                hit_r            = r_w0[lookup_set];
                hit_w            = w_w0[lookup_set];
                hit_x            = x_w0[lookup_set];
                hit_u            = u_w0[lookup_set];
                hit_g            = g_w0[lookup_set];
                lru_update_en    = 1'b1;
                lru_set_idx      = lookup_set;
                lru_accessed_way = 1'b0;  // Way 0 accessed → Way 1 becomes LRU
            end else if (hit_w1) begin
                tlb_hit          = 1'b1;
                hit_ppn          = ppn_w1[lookup_set];
                hit_r            = r_w1[lookup_set];
                hit_w            = w_w1[lookup_set];
                hit_x            = x_w1[lookup_set];
                hit_u            = u_w1[lookup_set];
                hit_g            = g_w1[lookup_set];
                lru_update_en    = 1'b1;
                lru_set_idx      = lookup_set;
                lru_accessed_way = 1'b1;  // Way 1 accessed → Way 0 becomes LRU
            end
        end else if (refill_en) begin
            lru_update_en    = 1'b1;
            lru_set_idx      = refill_set;
            lru_accessed_way = lru_way; // We fill lru_way, so that way is accessed
        end
    end

    // =========================================================================
    // LRU Controller instantiation
    // =========================================================================
    lru_controller #(
        .NUM_SETS(NUM_SETS),
        .WAYS(WAYS)
    ) u_lru (
        .clk          (clk),
        .rst_n        (rst_n),
        .update_en    (lru_update_en),
        .set_idx      (lru_set_idx),
        .accessed_way (lru_accessed_way),
        .query_set    (refill_set),
        .lru_way      (lru_way)
    );

    // =========================================================================
    // TLB Write (Refill) and Flush — Synchronous
    // =========================================================================
    integer i;

    always @(posedge clk) begin
        if (!rst_n) begin
            // ---------------------------------------------------------------
            // Reset: invalidate all entries
            // ---------------------------------------------------------------
            for (i = 0; i < NUM_SETS; i = i + 1) begin
                valid_w0[i] <= 1'b0;
                valid_w1[i] <= 1'b0;
            end

        end else if (flush_all) begin
            // ---------------------------------------------------------------
            // SFENCE.VMA with rs1=x0, rs2=x0 → flush ALL entries
            // ---------------------------------------------------------------
            for (i = 0; i < NUM_SETS; i = i + 1) begin
                valid_w0[i] <= 1'b0;
                valid_w1[i] <= 1'b0;
            end

        end else begin
            // ---------------------------------------------------------------
            // SFENCE.VMA with specific ASID → flush entries matching ASID
            // (skip Global entries)
            // ---------------------------------------------------------------
            if (flush_asid) begin
                for (i = 0; i < NUM_SETS; i = i + 1) begin
                    if (tag_asid_w0[i] == flush_asid_val && !g_w0[i])
                        valid_w0[i] <= 1'b0;
                    if (tag_asid_w1[i] == flush_asid_val && !g_w1[i])
                        valid_w1[i] <= 1'b0;
                end
            end

            // ---------------------------------------------------------------
            // SFENCE.VMA with specific VA → flush entry matching VPN
            // ---------------------------------------------------------------
            if (flush_va) begin
                begin : flush_va_block
                    reg [SET_BITS-1:0] fva_set;
                    reg [TAG_BITS-1:0] fva_tag;
                    fva_set = flush_va_val[SET_BITS-1:0];
                    fva_tag = flush_va_val[VPN_WIDTH-1:SET_BITS];
                    if (tag_vpn_w0[fva_set] == fva_tag) valid_w0[fva_set] <= 1'b0;
                    if (tag_vpn_w1[fva_set] == fva_tag) valid_w1[fva_set] <= 1'b0;
                end
            end

            // ---------------------------------------------------------------
            // Refill: install new TLB entry into LRU way
            // ---------------------------------------------------------------
            if (refill_en) begin
                if (lru_way == 1'b0) begin
                    // Replace Way 0
                    valid_w0   [refill_set] <= 1'b1;
                    tag_vpn_w0 [refill_set] <= refill_tag;
                    tag_asid_w0[refill_set] <= refill_asid;
                    ppn_w0     [refill_set] <= refill_ppn;
                    r_w0       [refill_set] <= refill_r;
                    w_w0       [refill_set] <= refill_w;
                    x_w0       [refill_set] <= refill_x;
                    u_w0       [refill_set] <= refill_u;
                    g_w0       [refill_set] <= refill_g;
                end else begin
                    // Replace Way 1
                    valid_w1   [refill_set] <= 1'b1;
                    tag_vpn_w1 [refill_set] <= refill_tag;
                    tag_asid_w1[refill_set] <= refill_asid;
                    ppn_w1     [refill_set] <= refill_ppn;
                    r_w1       [refill_set] <= refill_r;
                    w_w1       [refill_set] <= refill_w;
                    x_w1       [refill_set] <= refill_x;
                    u_w1       [refill_set] <= refill_u;
                    g_w1       [refill_set] <= refill_g;
                end
            end
        end
    end

endmodule
