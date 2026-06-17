// =============================================================================
// Module  : ptw (Page Table Walker — one-level)
// Project : MMU Design using Verilog HDL — Spec v2
// Spec    : One-level page table
//           PTE byte address = satp_base + VPN × 4
//           PTE layout: [31:12]=PPN, [11]=V, [10]=R, [9]=W, [8]=X, [7]=U
//           States: IDLE → READ → OUT → IDLE
//           BRAM model: 1-cycle registered read latency
//           Clock-enable gated; hold outputs when idle
// =============================================================================
`timescale 1ns/1ps

module ptw (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        clk_en,        // Clock enable (low power)

    // Request
    input  wire        req,
    input  wire [31:0] satp_base,     // Page-table base (byte address)
    input  wire [19:0] vpn,           // VPN to walk

    // Result — 1-cycle done pulse; outputs held until next request
    output reg         done,
    output reg         fault,         // V=0 in PTE
    output reg         bus_err,       // BRAM bus error
    output reg  [19:0] ppn,
    output reg         pte_r,
    output reg         pte_w,
    output reg         pte_x,
    output reg         pte_u,

    // Memory interface (BRAM, 1-cycle latency)
    output reg  [31:0] mem_addr,
    output reg         mem_req,
    input  wire [31:0] mem_rdata,
    input  wire        mem_ready,
    input  wire        mem_bus_err
);

localparam S_IDLE = 2'd0;
localparam S_READ = 2'd1;
localparam S_OUT  = 2'd2;

reg [1:0] state;

// PTE field decode from spec: [31:12]=PPN,[11]=V,[10]=R,[9]=W,[8]=X,[7]=U
wire        pte_v_w = mem_rdata[11];
wire        pte_r_w = mem_rdata[10];
wire        pte_w_w = mem_rdata[9];
wire        pte_x_w = mem_rdata[8];
wire        pte_u_w = mem_rdata[7];
wire [19:0] ppn_w   = mem_rdata[31:12];

always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        state    <= S_IDLE;
        done     <= 1'b0; fault   <= 1'b0; bus_err <= 1'b0;
        ppn      <= 20'h0;
        pte_r    <= 1'b0; pte_w <= 1'b0; pte_x <= 1'b0; pte_u <= 1'b0;
        mem_addr <= 32'h0; mem_req <= 1'b0;

    end else if (clk_en) begin
        // Default: deassert single-cycle pulses
        done    <= 1'b0; fault   <= 1'b0;
        bus_err <= 1'b0; mem_req <= 1'b0;

        case (state)
            // -----------------------------------------------------------------
            S_IDLE: begin
                if (req) begin
                    mem_addr <= satp_base + {vpn, 2'b00};   // VPN × 4
                    mem_req  <= 1'b1;
                    state    <= S_READ;
                end
            end

            // -----------------------------------------------------------------
            // Hold mem_req high until BRAM asserts ready (1-cycle latency)
            S_READ: begin
                mem_req <= 1'b1;
                if (mem_ready) begin
                    mem_req <= 1'b0;
                    done    <= 1'b1;
                    state   <= S_OUT;
                    if (mem_bus_err) begin
                        bus_err <= 1'b1;
                    end else if (!pte_v_w) begin
                        fault   <= 1'b1;
                    end else begin
                        ppn     <= ppn_w;
                        pte_r   <= pte_r_w; pte_w <= pte_w_w;
                        pte_x   <= pte_x_w; pte_u <= pte_u_w;
                    end
                end
            end

            // -----------------------------------------------------------------
            S_OUT: begin
                state <= S_IDLE;   // Idle one cycle, ready for next request
            end

            default: state <= S_IDLE;
        endcase
    end
    // else: hold all state and outputs (low-power idle)
end

endmodule
