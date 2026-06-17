// =============================================================================
// Module  : lru_controller
// Project : Memory Management Unit (MMU) Design using Verilog HDL
// Author  : VLSI Design Project
// Description:
//   1-bit LRU replacement controller for a 2-way set-associative TLB.
//   Each set maintains a single LRU bit:
//     lru_bit[set] = 0 → Way 0 is LRU (replace Way 0 next)
//     lru_bit[set] = 1 → Way 1 is LRU (replace Way 1 next)
//   The LRU bit is updated on every TLB access (hit or refill).
// =============================================================================

`timescale 1ns/1ps

module lru_controller #(
    parameter NUM_SETS = 16,   // Number of TLB sets
    parameter WAYS     = 2     // Number of ways (must be 2 for this implementation)
) (
    input  wire                       clk,
    input  wire                       rst_n,         // Active-low synchronous reset

    // Update interface (driven by TLB on hit or refill)
    input  wire                       update_en,     // 1 = update LRU state
    input  wire [$clog2(NUM_SETS)-1:0] set_idx,      // Which set to update
    input  wire                       accessed_way,  // Which way was just accessed (0 or 1)

    // Query interface (driven by TLB on miss to select victim)
    input  wire [$clog2(NUM_SETS)-1:0] query_set,    // Which set needs replacement
    output wire                        lru_way        // LRU way to replace (0 or 1)
);

    // -------------------------------------------------------------------------
    // LRU state storage — one bit per set
    // lru_bit[i] = 0 → Way 0 is Least Recently Used → evict Way 0
    // lru_bit[i] = 1 → Way 1 is Least Recently Used → evict Way 1
    // -------------------------------------------------------------------------
    reg [NUM_SETS-1:0] lru_bits;

    // -------------------------------------------------------------------------
    // Update LRU bit on access
    // When Way 0 is accessed → Way 1 becomes LRU → set bit to 1
    // When Way 1 is accessed → Way 0 becomes LRU → set bit to 0
    // -------------------------------------------------------------------------
    always @(posedge clk) begin
        if (!rst_n) begin
            lru_bits <= {NUM_SETS{1'b0}};  // Reset: Way 0 is LRU for all sets
        end else if (update_en) begin
            // The accessed way is now MRU → the other way becomes LRU
            lru_bits[set_idx] <= accessed_way ? 1'b0 : 1'b1;
        end
    end

    // -------------------------------------------------------------------------
    // LRU way output — combinational read
    // -------------------------------------------------------------------------
    assign lru_way = lru_bits[query_set];

endmodule
