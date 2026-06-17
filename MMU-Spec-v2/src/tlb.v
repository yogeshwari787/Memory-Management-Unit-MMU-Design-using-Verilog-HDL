// =============================================================================
// Module  : tlb
// Project : MMU Design using Verilog HDL — Spec v2
// Spec    : 4-way set-associative, 16 sets (64 entries)
//           Match on {ASID[7:0], VPN[19:0]}
//           PLRU replacement (3-bit binary tree per set)
//           Clock-enable gated for low power; hold outputs when idle
// =============================================================================
`timescale 1ns/1ps

module tlb (
    input  wire        clk,
    input  wire        rst_n,
    input  wire        clk_en,         // Clock enable — gate for low power

    // Lookup port
    input  wire [19:0] lu_vpn,
    input  wire [7:0]  lu_asid,
    input  wire        lu_en,
    output reg         hit,
    output reg  [19:0] hit_ppn,
    output reg         hit_r,
    output reg         hit_w,
    output reg         hit_x,
    output reg         hit_u,

    // Refill port
    input  wire        refill_en,
    input  wire [19:0] refill_vpn,
    input  wire [7:0]  refill_asid,
    input  wire [19:0] refill_ppn,
    input  wire        refill_r,
    input  wire        refill_w,
    input  wire        refill_x,
    input  wire        refill_u,

    // Flush (SFENCE.VMA equivalent)
    input  wire        flush_all
);

// ---------------------------------------------------------------------------
// Storage: 16 sets × 4 ways
// ---------------------------------------------------------------------------
reg [19:0] tag_vpn  [0:15][0:3];
reg [7:0]  tag_asid [0:15][0:3];
reg        tag_v    [0:15][0:3];
reg [19:0] dat_ppn  [0:15][0:3];
reg        dat_r    [0:15][0:3];
reg        dat_w    [0:15][0:3];
reg        dat_x    [0:15][0:3];
reg        dat_u    [0:15][0:3];

// ---------------------------------------------------------------------------
// PLRU: 3-bit binary tree per set
//          plru[2]
//         /       \
//      plru[1]  plru[0]
//      /  \      /  \
//    W0   W1   W2   W3
//
// Victim: plru[2]=0 → left  → plru[1]=0→W0, plru[1]=1→W1
//         plru[2]=1 → right → plru[0]=0→W2, plru[0]=1→W3
//
// Update on access to way W:
//   W0: {1,1,cur[0]}   W1: {1,0,cur[0]}
//   W2: {0,cur[1],1}   W3: {0,cur[1],0}
// ---------------------------------------------------------------------------
reg [2:0] plru_state [0:15];

wire [3:0] lu_set  = lu_vpn[3:0];
wire [3:0] rf_set  = refill_vpn[3:0];

// ---------------------------------------------------------------------------
// Combinational hit detection
// ---------------------------------------------------------------------------
reg        hit_c;
reg [1:0]  hit_way_c;
reg [19:0] hit_ppn_c;
reg        hit_r_c, hit_w_c, hit_x_c, hit_u_c;
integer lw;

always @(*) begin
    hit_c     = 1'b0;
    hit_way_c = 2'd0;
    hit_ppn_c = 20'h0;
    hit_r_c   = 1'b0; hit_w_c = 1'b0; hit_x_c = 1'b0; hit_u_c = 1'b0;
    for (lw = 0; lw < 4; lw = lw+1) begin
        if (lu_en && tag_v[lu_set][lw] &&
            (tag_vpn[lu_set][lw] == lu_vpn) &&
            (tag_asid[lu_set][lw] == lu_asid)) begin
            hit_c     = 1'b1;
            hit_way_c = lw[1:0];
            hit_ppn_c = dat_ppn[lu_set][lw];
            hit_r_c   = dat_r[lu_set][lw];
            hit_w_c   = dat_w[lu_set][lw];
            hit_x_c   = dat_x[lu_set][lw];
            hit_u_c   = dat_u[lu_set][lw];
        end
    end
end

// ---------------------------------------------------------------------------
// PLRU victim selection (combinational)
// ---------------------------------------------------------------------------
wire [2:0] plru_rf  = plru_state[rf_set];
wire [1:0] victim_w = plru_rf[2] ? (plru_rf[0] ? 2'd3 : 2'd2)
                                  : (plru_rf[1] ? 2'd1 : 2'd0);

// ---------------------------------------------------------------------------
// PLRU update function
// ---------------------------------------------------------------------------
function [2:0] plru_upd;
    input [1:0] way;
    input [2:0] cur;
    begin
        case (way)
            2'd0: plru_upd = {1'b1, 1'b1, cur[0]};
            2'd1: plru_upd = {1'b1, 1'b0, cur[0]};
            2'd2: plru_upd = {1'b0, cur[1], 1'b1};
            2'd3: plru_upd = {1'b0, cur[1], 1'b0};
            default: plru_upd = cur;
        endcase
    end
endfunction

// ---------------------------------------------------------------------------
// Sequential logic — gated by clk_en for low power; outputs hold when idle
// ---------------------------------------------------------------------------
integer s, w;
always @(posedge clk or negedge rst_n) begin
    if (!rst_n) begin
        for (s = 0; s < 16; s = s+1) begin
            plru_state[s] <= 3'b000;
            for (w = 0; w < 4; w = w+1) tag_v[s][w] <= 1'b0;
        end
        hit <= 1'b0; hit_ppn <= 20'h0;
        hit_r <= 1'b0; hit_w <= 1'b0; hit_x <= 1'b0; hit_u <= 1'b0;

    end else if (flush_all) begin
        // Invalidate all entries and reset PLRU (deterministic for tests)
        for (s = 0; s < 16; s = s+1) begin
            plru_state[s] <= 3'b000;
            for (w = 0; w < 4; w = w+1) tag_v[s][w] <= 1'b0;
        end
        hit <= 1'b0;

    end else if (clk_en) begin
        // Register lookup output (holds when clk_en=0)
        hit     <= hit_c;
        hit_ppn <= hit_ppn_c;
        hit_r   <= hit_r_c; hit_w <= hit_w_c;
        hit_x   <= hit_x_c; hit_u <= hit_u_c;

        // Update PLRU on hit
        if (lu_en && hit_c)
            plru_state[lu_set] <= plru_upd(hit_way_c, plru_state[lu_set]);

        // Refill victim way
        if (refill_en) begin
            tag_vpn  [rf_set][victim_w] <= refill_vpn;
            tag_asid [rf_set][victim_w] <= refill_asid;
            tag_v    [rf_set][victim_w] <= 1'b1;
            dat_ppn  [rf_set][victim_w] <= refill_ppn;
            dat_r    [rf_set][victim_w] <= refill_r;
            dat_w    [rf_set][victim_w] <= refill_w;
            dat_x    [rf_set][victim_w] <= refill_x;
            dat_u    [rf_set][victim_w] <= refill_u;
            plru_state[rf_set]          <= plru_upd(victim_w, plru_state[rf_set]);
        end
        // else: hold registered outputs (low-power idle)
    end
end

endmodule
