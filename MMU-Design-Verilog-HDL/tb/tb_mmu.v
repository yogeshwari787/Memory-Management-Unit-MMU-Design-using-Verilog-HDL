// =============================================================================
// Testbench   : tb_mmu
// Project     : Beginner-Friendly Memory Management Unit (MMU) Design
// Description :
//   Comprehensive, self-checking unit testbench for the beginner mmu module.
//   Verifies:
//     - Valid translation for read and write accesses
//     - Page fault detection on unmapped virtual pages (V=0)
//     - Protection fault detection on read-only pages (W=0)
//     - Protection fault detection on write-only or no-access pages (R=0, W=0)
//     - Translation bypass behavior when enable is low
//     - Boundary conditions (first and last pages/addresses in memory space)
// =============================================================================

`timescale 1ns/1ps

module tb_mmu;

    // -------------------------------------------------------------------------
    // Parameters (matching default DUT configurations)
    // -------------------------------------------------------------------------
    parameter VA_WIDTH  = 16;
    parameter PA_WIDTH  = 16;
    parameter PAGE_SIZE = 256;
    parameter PT_DEPTH  = 256;

    // -------------------------------------------------------------------------
    // Testbench Stimulus Signals
    // -------------------------------------------------------------------------
    reg                  clk;
    reg                  rst_n;
    reg                  enable;
    reg  [VA_WIDTH-1:0]  vaddr;
    reg                  wr_access;

    reg                  pt_write_en;
    reg  [7:0]           pt_write_vpn;
    reg  [7:0]           pt_write_ppn;
    reg                  pt_write_r;
    reg                  pt_write_w;
    reg                  pt_write_v;

    // -------------------------------------------------------------------------
    // DUT Output Signals
    // -------------------------------------------------------------------------
    wire [PA_WIDTH-1:0]  paddr;
    wire                 page_fault;
    wire                 prot_fault;
    wire                 trans_valid;

    // -------------------------------------------------------------------------
    // DUT Instantiation
    // -------------------------------------------------------------------------
    mmu #(
        .VA_WIDTH (VA_WIDTH),
        .PA_WIDTH (PA_WIDTH),
        .PAGE_SIZE(PAGE_SIZE),
        .PT_DEPTH (PT_DEPTH)
    ) u_mmu (
        .clk           (clk),
        .rst_n         (rst_n),
        .enable        (enable),
        .vaddr         (vaddr),
        .wr_access     (wr_access),
        .paddr         (paddr),
        .page_fault    (page_fault),
        .prot_fault    (prot_fault),
        .trans_valid   (trans_valid),
        .pt_write_en   (pt_write_en),
        .pt_write_vpn  (pt_write_vpn),
        .pt_write_ppn  (pt_write_ppn),
        .pt_write_r    (pt_write_r),
        .pt_write_w    (pt_write_w),
        .pt_write_v    (pt_write_v)
    );

    // -------------------------------------------------------------------------
    // Clock Generation (100 MHz clock)
    // -------------------------------------------------------------------------
    initial clk = 0;
    always #5 clk = ~clk;

    // -------------------------------------------------------------------------
    // Test Tracking Variables
    // -------------------------------------------------------------------------
    integer tests_run = 0;
    integer tests_passed = 0;
    integer tests_failed = 0;

    // -------------------------------------------------------------------------
    // Task: Write Page Table Entry
    // -------------------------------------------------------------------------
    task write_pte;
        input [7:0] vpn;
        input [7:0] ppn;
        input       r;
        input       w;
        input       v;
        begin
            @(negedge clk);
            pt_write_en  = 1'b1;
            pt_write_vpn = vpn;
            pt_write_ppn = ppn;
            pt_write_r   = r;
            pt_write_w   = w;
            pt_write_v   = v;
            @(negedge clk);
            pt_write_en  = 1'b0;
        end
    endtask

    // -------------------------------------------------------------------------
    // Task: Check Address Translation Output
    // -------------------------------------------------------------------------
    task check_translation;
        input [VA_WIDTH-1:0] test_va;
        input                test_wr;
        input [PA_WIDTH-1:0] exp_pa;
        input                exp_pf;
        input                exp_prot_f;
        input                exp_valid;
        input [255:0]        test_desc;
        begin
            // Drive combinational inputs on negative edge
            @(negedge clk);
            vaddr     = test_va;
            wr_access = test_wr;
            
            // Allow signals to settle, then evaluate
            #1;
            tests_run = tests_run + 1;
            if ((paddr === exp_pa) && 
                (page_fault === exp_pf) && 
                (prot_fault === exp_prot_f) && 
                (trans_valid === exp_valid)) begin
                $display("[PASS] %s (VA: %h, WR: %b) -> PA: %h, PF: %b, PROTF: %b, VAL: %b", 
                         test_desc, test_va, test_wr, paddr, page_fault, prot_fault, trans_valid);
                tests_passed = tests_passed + 1;
            end else begin
                $display("[FAIL] %s (VA: %h, WR: %b)", test_desc, test_va, test_wr);
                $display("       Expected: PA=%h, PF=%b, PROTF=%b, VAL=%b", exp_pa, exp_pf, exp_prot_f, exp_valid);
                $display("       Observed: PA=%h, PF=%b, PROTF=%b, VAL=%b", paddr, page_fault, prot_fault, trans_valid);
                tests_failed = tests_failed + 1;
            end
        end
    endtask

    // -------------------------------------------------------------------------
    // VCD Waveform Generation
    // -------------------------------------------------------------------------
    initial begin
        $dumpfile("waveforms/mmu_test.vcd");
        $dumpvars(0, tb_mmu);
    end

    // -------------------------------------------------------------------------
    // Main Stimulus Path
    // -------------------------------------------------------------------------
    initial begin
        $display("=================================================================");
        $display("  Beginner-Friendly MMU Unit Testbench — Starting");
        $display("=================================================================");

        // Reset state initialization
        rst_n        = 1'b0;
        enable       = 1'b0;
        vaddr        = 16'h0000;
        wr_access    = 1'b0;
        pt_write_en  = 1'b0;
        pt_write_vpn = 8'h00;
        pt_write_ppn = 8'h00;
        pt_write_r   = 1'b0;
        pt_write_w   = 1'b0;
        pt_write_v   = 1'b0;

        // Apply reset
        @(negedge clk);
        rst_n = 1'b1;
        @(negedge clk);

        // Enable translation mode
        enable = 1'b1;

        // ---------------------------------------------------------------------
        // Load Page Table Configuration
        // ---------------------------------------------------------------------
        // Page 0xAB: Valid, Read/Write, PPN = 0xCD
        write_pte(8'hAB, 8'hCD, 1'b1, 1'b1, 1'b1);
        
        // Page 0x33: Valid, Read-Only, PPN = 0x44
        write_pte(8'h33, 8'h44, 1'b1, 1'b0, 1'b1);
        
        // Page 0x55: Valid, No Access, PPN = 0x66
        write_pte(8'h55, 8'h66, 1'b0, 1'b0, 1'b1);

        // Boundary pages (0x00 and 0xFF)
        write_pte(8'h00, 8'h11, 1'b1, 1'b1, 1'b1);
        write_pte(8'hFF, 8'h22, 1'b1, 1'b1, 1'b1);

        // ---------------------------------------------------------------------
        // TEST CASES
        // ---------------------------------------------------------------------

        // Test 1: Valid Read Translation (VPN=0xAB, PPN=0xCD, offset=0x12)
        check_translation(16'hAB12, 1'b0, 16'hCD12, 1'b0, 1'b0, 1'b1, "T1: Valid Read Access");

        // Test 2: Valid Write Translation (VPN=0xAB, PPN=0xCD, offset=0x34)
        check_translation(16'hAB34, 1'b1, 16'hCD34, 1'b0, 1'b0, 1'b1, "T2: Valid Write Access");

        // Test 3: Read-Only Page Read (VPN=0x33, PPN=0x44, offset=0x56)
        check_translation(16'h3356, 1'b0, 16'h4456, 1'b0, 1'b0, 1'b1, "T3: Read from Read-Only Page");

        // Test 4: Read-Only Page Write Violation (VPN=0x33, PPN=0x44, offset=0x78)
        check_translation(16'h3378, 1'b1, 16'h0000, 1'b0, 1'b1, 1'b0, "T4: Write to Read-Only Page (Prot Fault)");

        // Test 5: No-Access Page Read Violation (VPN=0x55, PPN=0x66, offset=0x9A)
        check_translation(16'h559A, 1'b0, 16'h0000, 1'b0, 1'b1, 1'b0, "T5: Read from No-Access Page (Prot Fault)");

        // Test 6: Unmapped Page Access (VPN=0xEE is not mapped)
        check_translation(16'hEE00, 1'b0, 16'h0000, 1'b1, 1'b0, 1'b0, "T6: Read from Unmapped Page (Page Fault)");

        // Test 7: Translation Disabled State (Bypass checks, output zero/default)
        @(negedge clk);
        enable = 1'b0;
        check_translation(16'hAB12, 1'b0, 16'h0000, 1'b0, 1'b0, 1'b0, "T7: Access with MMU Disabled");
        
        @(negedge clk);
        enable = 1'b1;

        // Test 8: Boundary Address - Start of Memory (VPN=0x00, PPN=0x11, offset=0x00)
        check_translation(16'h0000, 1'b0, 16'h1100, 1'b0, 1'b0, 1'b1, "T8: Boundary Address (Zero Page)");

        // Test 9: Boundary Address - End of Memory (VPN=0xFF, PPN=0x22, offset=0xFF)
        check_translation(16'hFFFF, 1'b1, 16'h22FF, 1'b0, 1'b0, 1'b1, "T9: Boundary Address (Max Page)");

        // ---------------------------------------------------------------------
        // Final Results Summary
        // ---------------------------------------------------------------------
        $display("\n=================================================================");
        $display("  Beginner-Friendly MMU Testbench Complete");
        $display("  Tests Run    : %0d", tests_run);
        $display("  Tests Passed : %0d", tests_passed);
        $display("  Tests Failed : %0d", tests_failed);
        if (tests_failed == 0)
            $display("  *** ALL TESTS PASSED SUCCESSFULLY ***");
        else
            $display("  *** TEST BENCH FAILED WITH %0d ERRORS ***", tests_failed);
        $display("=================================================================");
        $finish;
    end

endmodule
