// =============================================================================
// Module  : mmu (Top-Level Integration)
// Project : MMU Design using Verilog HDL — Spec v2
// Spec    : Integrates TLB, PTW, Permission Checker + CSR control
//           CSRs: satp_base, satp_asid, enable
//           Bypass mode (enable=0): PA = VA
//           Translation mode: TLB → PTW → Permission check → PA / fault
//           Clock-enable gating for TLB and PTW (low power)
//           Hold outputs when idle
//
// FSM states: IDLE → TLB_WAIT → TLB_CHECK → PTW → PERM → IDLE
// =============================================================================
`timescale 1ns/1ps

module mmu (
    input  wire        clk,
    input  wire        rst_n,

    // CPU request
    input  wire [31:0] va,
    input  wire [1:0]  access_type,    // 00=Load, 01=Store, 10=IFetch
    input  wire        priv_mode,      // 0=User, 1=Supervisor
    input  wire        req,

    // CPU response (registered; hold when idle)
    output reg  [31:0] pa,
    output reg         valid,
    output reg         busy,
    output reg         page_fault,
    output reg         execute_fault,
    output reg         bus_fault,

    // CSR control
    input  wire [31:0] csr_satp_base,  // Page-table base address
    input  wire [7:0]  csr_satp_asid,  // Current ASID
    input  wire        csr_enable,     // 1=translate, 0=bypass

    // Memory interface (pass-through from PTW to external BRAM)
    output wire [31:0] mem_addr,
    output wire        mem_req,
    input  wire [31:0] mem_rdata,
    input  wire        mem_ready,
    input  wire        mem_bus_err,

    // Flush (SFENCE.VMA)
    input  wire        flush_all
);

// ---------------------------------------------------------------------------
// FSM encoding
// ---------------------------------------------------------------------------
localparam S_IDLE      = 3'd0;
localparam S_TLB_WAIT  = 3'd1;   // lu_en asserted; TLB computes this cycle
localparam S_TLB_CHECK = 3'd2;   // Read registered TLB hit output
localparam S_PTW       = 3'd3;   // PTW running
localparam S_PERM      = 3'd4;   // Combinational perm check + output

reg [2:0] state;

// ---------------------------------------------------------------------------
// Latched request fields
// ---------------------------------------------------------------------------
reg [31:0] va_r;
reg [1:0]  at_r;
reg        pm_r;
reg [19:0] result_ppn;

// ---------------------------------------------------------------------------
// Clock enables (gated for low power)
// ---------------------------------------------------------------------------
reg clk_en_tlb, clk_en_ptw;

// ---------------------------------------------------------------------------
// TLB wires
// ---------------------------------------------------------------------------
reg        tlb_lu_en;
wire       tlb_hit;
wire[19:0] tlb_ppn;
wire       tlb_r, tlb_w, tlb_x, tlb_u;

reg        tlb_refill_en;
reg [19:0] tlb_rf_ppn;
reg        tlb_rf_r, tlb_rf_w, tlb_rf_x, tlb_rf_u;

// ---------------------------------------------------------------------------
// PTW wires
// ---------------------------------------------------------------------------
reg        ptw_req_r;
wire       ptw_done, ptw_fault_w, ptw_bus_err_w;
wire[19:0] ptw_ppn_w;
wire       ptw_r_w, ptw_w_w, ptw_x_w, ptw_u_w;

// ---------------------------------------------------------------------------
// Permission checker wires
// ---------------------------------------------------------------------------
reg        perm_r_r, perm_w_r, perm_x_r, perm_u_r;
wire       perm_allow, perm_pf, perm_xf;

// ---------------------------------------------------------------------------
// Sub-module instances
// ---------------------------------------------------------------------------
tlb u_tlb (
    .clk        (clk),         .rst_n      (rst_n),
    .clk_en     (clk_en_tlb),
    .lu_vpn     (va_r[31:12]), .lu_asid    (csr_satp_asid),
    .lu_en      (tlb_lu_en),
    .hit        (tlb_hit),     .hit_ppn    (tlb_ppn),
    .hit_r      (tlb_r),       .hit_w      (tlb_w),
    .hit_x      (tlb_x),       .hit_u      (tlb_u),
    .refill_en  (tlb_refill_en),
    .refill_vpn (va_r[31:12]), .refill_asid(csr_satp_asid),
    .refill_ppn (tlb_rf_ppn),
    .refill_r   (tlb_rf_r),    .refill_w   (tlb_rf_w),
    .refill_x   (tlb_rf_x),    .refill_u   (tlb_rf_u),
    .flush_all  (flush_all)
);

ptw u_ptw (
    .clk        (clk),         .rst_n      (rst_n),
    .clk_en     (clk_en_ptw),
    .req        (ptw_req_r),   .satp_base  (csr_satp_base),
    .vpn        (va_r[31:12]),
    .done       (ptw_done),    .fault      (ptw_fault_w),
    .bus_err    (ptw_bus_err_w),
    .ppn        (ptw_ppn_w),
    .pte_r      (ptw_r_w),     .pte_w      (ptw_w_w),
    .pte_x      (ptw_x_w),     .pte_u      (ptw_u_w),
    .mem_addr   (mem_addr),    .mem_req    (mem_req),
    .mem_rdata  (mem_rdata),   .mem_ready  (mem_ready),
    .mem_bus_err(mem_bus_err)
);

perm u_perm (
    .pte_v        (1'b1),      // Only reached after V=1 confirmed by PTW/TLB
    .pte_r        (perm_r_r),  .pte_w (perm_w_r),
    .pte_x        (perm_x_r),  .pte_u (perm_u_r),
    .access_type  (at_r),      .priv_mode (pm_r),
    .allow        (perm_allow),
    .page_fault   (perm_pf),
    .execute_fault(perm_xf)
);

// ---------------------------------------------------------------------------
// FSM
// ---------------------------------------------------------------------------
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        state         <= S_IDLE;
        va_r          <= 32'h0;  at_r <= 2'b0;  pm_r <= 1'b0;
        result_ppn    <= 20'h0;
        pa            <= 32'h0;  valid         <= 1'b0;  busy <= 1'b0;
        page_fault    <= 1'b0;   execute_fault <= 1'b0;  bus_fault <= 1'b0;
        clk_en_tlb    <= 1'b0;   clk_en_ptw    <= 1'b0;
        tlb_lu_en     <= 1'b0;   tlb_refill_en <= 1'b0;
        tlb_rf_ppn    <= 20'h0;
        tlb_rf_r      <= 1'b0;   tlb_rf_w <= 1'b0;
        tlb_rf_x      <= 1'b0;   tlb_rf_u <= 1'b0;
        ptw_req_r     <= 1'b0;
        perm_r_r      <= 1'b0;   perm_w_r <= 1'b0;
        perm_x_r      <= 1'b0;   perm_u_r <= 1'b0;
    end else begin
        // ---- Defaults: deassert all single-cycle control signals ----
        valid         <= 1'b0;  page_fault    <= 1'b0;
        execute_fault <= 1'b0;  bus_fault     <= 1'b0;
        tlb_lu_en     <= 1'b0;  tlb_refill_en <= 1'b0;
        ptw_req_r     <= 1'b0;
        clk_en_tlb    <= 1'b0;  clk_en_ptw    <= 1'b0;

        case (state)
            // ==============================================================
            S_IDLE: begin
                busy <= 1'b0;
                if (req) begin
                    va_r <= va;  at_r <= access_type;  pm_r <= priv_mode;
                    if (!csr_enable) begin
                        // BYPASS: PA = VA, no translation
                        pa    <= va;
                        valid <= 1'b1;
                    end else begin
                        // Start TLB lookup
                        clk_en_tlb <= 1'b1;
                        tlb_lu_en  <= 1'b1;
                        state      <= S_TLB_WAIT;
                    end
                end
            end

            // ==============================================================
            // TLB combinational lookup completes; output registers this cycle
            S_TLB_WAIT: begin
                state <= S_TLB_CHECK;
                // clk_en_tlb=0 (default) → TLB holds registered output next cycle
            end

            // ==============================================================
            // Read the TLB registered hit output
            S_TLB_CHECK: begin
                if (tlb_hit) begin
                    result_ppn <= tlb_ppn;
                    perm_r_r   <= tlb_r;  perm_w_r <= tlb_w;
                    perm_x_r   <= tlb_x;  perm_u_r <= tlb_u;
                    state      <= S_PERM;
                end else begin
                    busy       <= 1'b1;
                    clk_en_ptw <= 1'b1;
                    ptw_req_r  <= 1'b1;
                    state      <= S_PTW;
                end
            end

            // ==============================================================
            S_PTW: begin
                busy       <= 1'b1;
                clk_en_ptw <= 1'b1;
                if (ptw_done) begin
                    if (ptw_bus_err_w) begin
                        bus_fault <= 1'b1;  valid <= 1'b1;  state <= S_IDLE;
                    end else if (ptw_fault_w) begin
                        page_fault <= 1'b1;  valid <= 1'b1;  state <= S_IDLE;
                    end else begin
                        // Valid PTE: latch result, refill TLB, check permissions
                        result_ppn    <= ptw_ppn_w;
                        perm_r_r      <= ptw_r_w;  perm_w_r <= ptw_w_w;
                        perm_x_r      <= ptw_x_w;  perm_u_r <= ptw_u_w;
                        tlb_rf_ppn    <= ptw_ppn_w;
                        tlb_rf_r      <= ptw_r_w;  tlb_rf_w <= ptw_w_w;
                        tlb_rf_x      <= ptw_x_w;  tlb_rf_u <= ptw_u_w;
                        clk_en_tlb    <= 1'b1;
                        tlb_refill_en <= 1'b1;
                        state         <= S_PERM;
                    end
                end
            end

            // ==============================================================
            // Combinational perm checker evaluates perm_r_r/w_r/x_r/u_r
            S_PERM: begin
                if (perm_allow) begin
                    pa    <= {result_ppn, va_r[11:0]};
                    valid <= 1'b1;
                end else if (perm_xf) begin
                    execute_fault <= 1'b1;  valid <= 1'b1;
                end else begin
                    page_fault <= 1'b1;  valid <= 1'b1;
                end
                busy  <= 1'b0;
                state <= S_IDLE;
            end

            default: state <= S_IDLE;
        endcase
    end
end

endmodule
