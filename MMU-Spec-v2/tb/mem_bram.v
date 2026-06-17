// =============================================================================
// Module  : mem_bram (BRAM Page Table Model)
// Project : MMU Design using Verilog HDL — Spec v2
// Spec    : Synchronous BRAM, 32-bit PTEs, 1024 entries, 1-cycle read latency
//           bus_err asserted for word_addr >= 1024
//
// PTE layout: [31:12]=PPN, [11]=V, [10]=R, [9]=W, [8]=X, [7]=U
//
// Pre-loaded page table (satp_base = 0x0000_0000):
//   Value = (PPN << 12) | (V<<11) | (R<<10) | (W<<9) | (X<<8) | (U<<7)
//
//   word[0]  VPN=0x00000: PPN=0x100, V=1,R=1,W=1,X=0,U=1 = 0x00100E80
//   word[1]  VPN=0x00001: PPN=0x200, V=1,R=0,W=0,X=1,U=1 = 0x00200980
//   word[2]  VPN=0x00002: PPN=0x300, V=1,R=1,W=1,X=0,U=0 = 0x00300E00
//   word[3]  VPN=0x00003: V=0 (invalid) = 0x00000000
//   word[4]  VPN=0x00004: PPN=0x400, V=1,R=1,W=1,X=0,U=1 = 0x00400E80
//   word[16] VPN=0x00010: PPN=0x500, V=1,R=1,W=1,X=0,U=1 = 0x00500E80
//   word[32] VPN=0x00020: PPN=0x600, V=1,R=1,W=1,X=0,U=1 = 0x00600E80
//   word[48] VPN=0x00030: PPN=0x700, V=1,R=1,W=1,X=0,U=1 = 0x00700E80
//   word[64] VPN=0x00040: PPN=0x800, V=1,R=1,W=1,X=0,U=1 = 0x00800E80
// =============================================================================
`timescale 1ns/1ps

module mem_bram #(
    parameter DEPTH = 1024
) (
    input  wire        clk,
    input  wire [31:0] addr,        // Byte address (word-aligned)
    input  wire        req,
    output reg  [31:0] rdata,
    output reg         ready,
    output reg         bus_err
);

reg [31:0] mem [0:DEPTH-1];

wire [29:0] waddr = addr[31:2];    // Byte → word address
wire        ok    = (waddr < DEPTH);

integer i;
initial begin
    for (i = 0; i < DEPTH; i = i+1) mem[i] = 32'h0;

    // -----------------------------------------------------------------------
    // Page table entries
    // -----------------------------------------------------------------------
    mem[0]  = 32'h00100E80;  // VPN=0:  PPN=0x100 R=1 W=1 X=0 U=1 V=1
    mem[1]  = 32'h00200980;  // VPN=1:  PPN=0x200 R=0 W=0 X=1 U=1 V=1
    mem[2]  = 32'h00300E00;  // VPN=2:  PPN=0x300 R=1 W=1 X=0 U=0 V=1
    mem[3]  = 32'h00000000;  // VPN=3:  invalid (V=0) → page fault
    mem[4]  = 32'h00400E80;  // VPN=4:  PPN=0x400 R=1 W=1 X=0 U=1 V=1
    // PLRU eviction test — all map to set 0 (VPN[3:0]=0):
    mem[16] = 32'h00500E80;  // VPN=16: PPN=0x500 R=1 W=1 X=0 U=1 V=1
    mem[32] = 32'h00600E80;  // VPN=32: PPN=0x600 R=1 W=1 X=0 U=1 V=1
    mem[48] = 32'h00700E80;  // VPN=48: PPN=0x700 R=1 W=1 X=0 U=1 V=1
    mem[64] = 32'h00800E80;  // VPN=64: PPN=0x800 R=1 W=1 X=0 U=1 V=1
end

// Synchronous read — 1-cycle latency (registered output)
always @(posedge clk) begin
    if (req) begin
        if (ok) begin
            rdata   <= mem[waddr];
            ready   <= 1'b1;
            bus_err <= 1'b0;
        end else begin
            rdata   <= 32'hDEAD_BEEF;
            ready   <= 1'b1;
            bus_err <= 1'b1;    // Bus error for out-of-range
        end
    end else begin
        ready   <= 1'b0;
        bus_err <= 1'b0;
        rdata   <= 32'h0;
    end
end

endmodule
