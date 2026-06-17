// =============================================================================
// Module      : mmu
// Project     : Beginner-Friendly Memory Management Unit (MMU) Design
// Target Board: FPGA / Simulation
// Description :
//   A parameterized, direct-mapped Memory Management Unit (MMU) designed
//   specifically for educational and beginner purposes.
//   It features:
//     - 16-bit Virtual Address (VA) to 16-bit Physical Address (PA) translation
//     - 256-byte page size (8-bit Page Offset, 8-bit Virtual Page Number)
//     - Configurable Page Table stored in internal registers
//     - Permission validation (Read/Write access flags checked against PTE)
//     - Synchronous write port for configuring the page table
//     - Combinational (instantaneous) address translation for ease of study
//     - Detailed status outputs: Page Fault, Protection Fault, and Translation Valid
// =============================================================================

`timescale 1ns/1ps

module mmu #(
    parameter VA_WIDTH     = 16,   // Virtual Address width
    parameter PA_WIDTH     = 16,   // Physical Address width
    parameter PAGE_SIZE    = 256,  // Page size in bytes (must be power of 2)
    parameter PT_DEPTH     = 256   // Number of page table entries (2^VPN_WIDTH)
) (
    input  wire                  clk,            // System clock for writing page table
    input  wire                  rst_n,          // Active-low synchronous reset

    // Control and Translation Signals
    input  wire                  enable,         // Enable translation (1 = translate, 0 = bypass/disabled)
    input  wire [VA_WIDTH-1:0]   vaddr,          // Virtual address input
    input  wire                  wr_access,      // Access type (1 = Write, 0 = Read)

    // Translation Results
    output reg  [PA_WIDTH-1:0]   paddr,          // Translated physical address output
    output reg                   page_fault,     // High if page is invalid (Page Fault)
    output reg                   prot_fault,     // High if permission violation occurs (Protection Fault)
    output reg                   trans_valid,    // High if translation succeeded without faults

    // Page Table Configuration Port (Allows testbench/CPU to load entries)
    input  wire                  pt_write_en,    // Enable write to Page Table
    input  wire [$clog2(PT_DEPTH)-1:0] pt_write_vpn, // VPN index to write to
    input  wire [PA_WIDTH-$clog2(PAGE_SIZE)-1:0] pt_write_ppn, // PPN value to load
    input  wire                  pt_write_r,     // Read permission bit to load
    input  wire                  pt_write_w,     // Write permission bit to load
    input  wire                  pt_write_v      // Valid bit to load
);

    // =========================================================================
    // Address Breakdown Calculations
    // =========================================================================
    localparam OFFSET_WIDTH = $clog2(PAGE_SIZE);          // Offset bits (e.g., log2(256) = 8 bits)
    localparam VPN_WIDTH    = VA_WIDTH - OFFSET_WIDTH;    // Virtual Page Number bits (16 - 8 = 8 bits)
    localparam PPN_WIDTH    = PA_WIDTH - OFFSET_WIDTH;    // Physical Frame Number bits (16 - 8 = 8 bits)

    // =========================================================================
    // Page Table Storage Format (Width = PPN_WIDTH + Read_bit + Write_bit + Valid_bit)
    // Entry fields:
    //   [PPN_WIDTH+2 : 3] -> Physical Page Number (PPN)
    //   [2]               -> Read Permission (R)
    //   [1]               -> Write Permission (W)
    //   [0]               -> Valid (V)
    // =========================================================================
    localparam ENTRY_WIDTH = PPN_WIDTH + 3;
    reg [ENTRY_WIDTH-1:0] page_table [0:PT_DEPTH-1];

    // =========================================================================
    // Extraction of Address Fields
    // =========================================================================
    wire [VPN_WIDTH-1:0]    vpn    = vaddr[VA_WIDTH-1:OFFSET_WIDTH];
    wire [OFFSET_WIDTH-1:0] offset = vaddr[OFFSET_WIDTH-1:0];

    // Extract selected Page Table Entry (PTE) fields combinationally
    wire [ENTRY_WIDTH-1:0]  selected_pte = page_table[vpn];
    wire [PPN_WIDTH-1:0]    pte_ppn      = selected_pte[ENTRY_WIDTH-1:3];
    wire                    pte_r        = selected_pte[2];
    wire                    pte_w        = selected_pte[1];
    wire                    pte_v        = selected_pte[0];

    // =========================================================================
    // Page Table Writing (Synchronous)
    // =========================================================================
    integer idx;
    always @(posedge clk) begin
        if (!rst_n) begin
            // Clear page table on reset
            for (idx = 0; idx < PT_DEPTH; idx = idx + 1) begin
                page_table[idx] <= {ENTRY_WIDTH{1'b0}};
            end
        end else if (pt_write_en) begin
            // Load custom mapping
            page_table[pt_write_vpn] <= {pt_write_ppn, pt_write_r, pt_write_w, pt_write_v};
        end
    end

    // =========================================================================
    // Address Translation Logic (Combinational)
    // =========================================================================
    always @(*) begin
        // Default Outputs when disabled
        paddr        = {PA_WIDTH{1'b0}};
        page_fault   = 1'b0;
        prot_fault   = 1'b0;
        trans_valid  = 1'b0;

        if (enable) begin
            // 1. Check if the page table entry is valid
            if (!pte_v) begin
                // Entry is invalid -> Page Fault (translation fails immediately)
                page_fault   = 1'b1;
                prot_fault   = 1'b0;
                trans_valid  = 1'b0;
                paddr        = {PA_WIDTH{1'b0}};
            end else begin
                // 2. Check access permissions (Read/Write)
                if (wr_access && !pte_w) begin
                    // Write access requested but page is read-only -> Protection Fault
                    page_fault   = 1'b0;
                    prot_fault   = 1'b1;
                    trans_valid  = 1'b0;
                    paddr        = {PA_WIDTH{1'b0}};
                end else if (!wr_access && !pte_r) begin
                    // Read access requested but page is not readable -> Protection Fault
                    page_fault   = 1'b0;
                    prot_fault   = 1'b1;
                    trans_valid  = 1'b0;
                    paddr        = {PA_WIDTH{1'b0}};
                end else begin
                    // 3. Translation successful
                    page_fault   = 1'b0;
                    prot_fault   = 1'b0;
                    trans_valid  = 1'b1;
                    paddr        = {pte_ppn, offset}; // Concatenate PPN and Offset
                end
            end
        end
    end

endmodule
