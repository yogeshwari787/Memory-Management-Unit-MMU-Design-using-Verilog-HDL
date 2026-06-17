// =============================================================================
// Testbench : tb_tlb
// Project   : Memory Management Unit (MMU) Design using Verilog HDL
// Description:
//   Unit testbench for the 2-way set-associative TLB module.
//   Tests covered:
//     1. Cold miss on empty TLB
//     2. Refill + subsequent hit
//     3. ASID match and mismatch
//     4. Two-way capacity — refill both ways in same set
//     5. LRU eviction — third refill replaces LRU way
//     6. SFENCE.VMA flush_all
//     7. SFENCE.VMA flush_asid (selective)
//     8. SFENCE.VMA flush_va (selective by VPN)
//     9. Global page hit ignoring ASID
//    10. Permission bit correctness on hit
//
//   Self-checking: Each test prints PASS/FAIL with descriptive messages.
//   VCD dump: Generates waveforms/tlb_test.vcd for GTKWave analysis.
// =============================================================================

`timescale 1ns/1ps

module tb_tlb;

    // -------------------------------------------------------------------------
    // Parameters (match DUT defaults)
    // -------------------------------------------------------------------------
    parameter NUM_SETS   = 16;
    parameter WAYS       = 2;
    parameter VPN_WIDTH  = 20;
    parameter PPN_WIDTH  = 20;
    parameter ASID_WIDTH = 9;

    // -------------------------------------------------------------------------
    // Clock and Reset
    // -------------------------------------------------------------------------
    reg clk;
    reg rst_n;

    initial clk = 0;
    always #5 clk = ~clk; // 100 MHz clock (10 ns period)

    // -------------------------------------------------------------------------
    // DUT Signals
    // -------------------------------------------------------------------------
    reg [VPN_WIDTH-1:0]   lookup_vpn;
    reg [ASID_WIDTH-1:0]  lookup_asid;
    reg                   lookup_en;

    wire                  tlb_hit;
    wire [PPN_WIDTH-1:0]  hit_ppn;
    wire                  hit_r, hit_w, hit_x, hit_u, hit_g;

    reg                   refill_en;
    reg [VPN_WIDTH-1:0]   refill_vpn;
    reg [ASID_WIDTH-1:0]  refill_asid;
    reg [PPN_WIDTH-1:0]   refill_ppn;
    reg                   refill_r, refill_w, refill_x, refill_u, refill_g;

    reg                   flush_all;
    reg                   flush_asid;
    reg [ASID_WIDTH-1:0]  flush_asid_val;
    reg                   flush_va;
    reg [VPN_WIDTH-1:0]   flush_va_val;

    // -------------------------------------------------------------------------
    // DUT Instantiation
    // -------------------------------------------------------------------------
    tlb #(
        .NUM_SETS  (NUM_SETS),
        .WAYS      (WAYS),
        .VPN_WIDTH (VPN_WIDTH),
        .PPN_WIDTH (PPN_WIDTH),
        .ASID_WIDTH(ASID_WIDTH)
    ) dut (
        .clk            (clk),
        .rst_n          (rst_n),
        .lookup_vpn     (lookup_vpn),
        .lookup_asid    (lookup_asid),
        .lookup_en      (lookup_en),
        .tlb_hit        (tlb_hit),
        .hit_ppn        (hit_ppn),
        .hit_r          (hit_r),
        .hit_w          (hit_w),
        .hit_x          (hit_x),
        .hit_u          (hit_u),
        .hit_g          (hit_g),
        .refill_en      (refill_en),
        .refill_vpn     (refill_vpn),
        .refill_asid    (refill_asid),
        .refill_ppn     (refill_ppn),
        .refill_r       (refill_r),
        .refill_w       (refill_w),
        .refill_x       (refill_x),
        .refill_u       (refill_u),
        .refill_g       (refill_g),
        .flush_all      (flush_all),
        .flush_asid     (flush_asid),
        .flush_asid_val (flush_asid_val),
        .flush_va       (flush_va),
        .flush_va_val   (flush_va_val)
    );

    // -------------------------------------------------------------------------
    // Test tracking
    // -------------------------------------------------------------------------
    integer pass_count = 0;
    integer fail_count = 0;
    integer test_num   = 0;

    task check;
        input [255:0] test_name;
        input         condition;
        begin
            test_num = test_num + 1;
            if (condition) begin
                $display("[PASS] Test %0d: %0s", test_num, test_name);
                pass_count = pass_count + 1;
            end else begin
                $display("[FAIL] Test %0d: %0s", test_num, test_name);
                fail_count = fail_count + 1;
            end
        end
    endtask

    task reset_inputs;
        begin
            lookup_vpn    = 0;
            lookup_asid   = 0;
            lookup_en     = 0;
            refill_en     = 0;
            refill_vpn    = 0;
            refill_asid   = 0;
            refill_ppn    = 0;
            refill_r      = 0;
            refill_w      = 0;
            refill_x      = 0;
            refill_u      = 0;
            refill_g      = 0;
            flush_all     = 0;
            flush_asid    = 0;
            flush_asid_val = 0;
            flush_va      = 0;
            flush_va_val  = 0;
        end
    endtask

    // -------------------------------------------------------------------------
    // VCD Dump
    // -------------------------------------------------------------------------
    initial begin
        $dumpfile("waveforms/tlb_test.vcd");
        $dumpvars(0, tb_tlb);
    end

    // -------------------------------------------------------------------------
    // Main Test Sequence
    // -------------------------------------------------------------------------
    initial begin
        $display("===========================================================");
        $display("  TLB Unit Testbench — Starting");
        $display("===========================================================");

        // Initialize
        reset_inputs;
        rst_n = 0;
        @(posedge clk);
        @(posedge clk);
        rst_n = 1;
        @(posedge clk);

        // =================================================================
        // TEST 1: Cold miss — lookup on empty TLB should miss
        // =================================================================
        $display("\n--- Test 1: Cold Miss on Empty TLB ---");
        lookup_vpn  = 20'hABCDE;
        lookup_asid = 9'h01;
        lookup_en   = 1;
        @(posedge clk);
        #1; // Allow combinational logic to settle
        check("Cold miss should not hit", tlb_hit == 1'b0);
        lookup_en = 0;
        @(posedge clk);

        // =================================================================
        // TEST 2: Refill + Hit — install entry, then look up same VPN
        // =================================================================
        $display("\n--- Test 2: Refill then Hit ---");
        // Refill: VPN=0xABCDE, ASID=1, PPN=0x12345, R=1,W=1,X=0,U=1,G=0
        refill_en   = 1;
        refill_vpn  = 20'hABCDE;
        refill_asid = 9'h01;
        refill_ppn  = 20'h12345;
        refill_r    = 1;
        refill_w    = 1;
        refill_x    = 0;
        refill_u    = 1;
        refill_g    = 0;
        @(posedge clk);
        refill_en = 0;
        @(posedge clk);

        // Lookup same VPN+ASID
        lookup_vpn  = 20'hABCDE;
        lookup_asid = 9'h01;
        lookup_en   = 1;
        @(posedge clk);
        #1;
        check("Hit after refill", tlb_hit == 1'b1);
        check("PPN correct on hit", hit_ppn == 20'h12345);
        check("R bit correct", hit_r == 1'b1);
        check("W bit correct", hit_w == 1'b1);
        check("X bit correct", hit_x == 1'b0);
        check("U bit correct", hit_u == 1'b1);
        lookup_en = 0;
        @(posedge clk);

        // =================================================================
        // TEST 3: ASID mismatch — same VPN, different ASID → miss
        // =================================================================
        $display("\n--- Test 3: ASID Mismatch ---");
        lookup_vpn  = 20'hABCDE;
        lookup_asid = 9'h02; // Different ASID
        lookup_en   = 1;
        @(posedge clk);
        #1;
        check("ASID mismatch causes miss", tlb_hit == 1'b0);
        lookup_en = 0;
        @(posedge clk);

        // =================================================================
        // TEST 4: Fill both ways in same set
        // =================================================================
        $display("\n--- Test 4: Fill Both Ways ---");
        // Entry 2 in same set (VPN with same lower 4 bits as 0xABCDE)
        // 0xABCDE lower 4 = 0xE, so use VPN=0x1111E (same set)
        refill_en   = 1;
        refill_vpn  = 20'h1111E;
        refill_asid = 9'h01;
        refill_ppn  = 20'h55555;
        refill_r    = 1;
        refill_w    = 0;
        refill_x    = 1;
        refill_u    = 0;
        refill_g    = 0;
        @(posedge clk);
        refill_en = 0;
        @(posedge clk);

        // Both entries should hit
        lookup_vpn  = 20'hABCDE;
        lookup_asid = 9'h01;
        lookup_en   = 1;
        @(posedge clk);
        #1;
        check("First entry still hits", tlb_hit == 1'b1 && hit_ppn == 20'h12345);
        lookup_en = 0;
        @(posedge clk);

        lookup_vpn  = 20'h1111E;
        lookup_asid = 9'h01;
        lookup_en   = 1;
        @(posedge clk);
        #1;
        check("Second entry hits", tlb_hit == 1'b1 && hit_ppn == 20'h55555);
        check("Second entry X bit", hit_x == 1'b1);
        check("Second entry W bit", hit_w == 1'b0);
        lookup_en = 0;
        @(posedge clk);

        // =================================================================
        // TEST 5: LRU eviction — third entry in same set evicts LRU
        // =================================================================
        $display("\n--- Test 5: LRU Eviction ---");
        refill_en   = 1;
        refill_vpn  = 20'h2222E; // Same set (lower nibble = E)
        refill_asid = 9'h01;
        refill_ppn  = 20'h99999;
        refill_r    = 1;
        refill_w    = 1;
        refill_x    = 1;
        refill_u    = 1;
        refill_g    = 0;
        @(posedge clk);
        refill_en = 0;
        @(posedge clk);

        // New entry should hit
        lookup_vpn  = 20'h2222E;
        lookup_asid = 9'h01;
        lookup_en   = 1;
        @(posedge clk);
        #1;
        check("Third entry (after eviction) hits", tlb_hit == 1'b1 && hit_ppn == 20'h99999);
        lookup_en = 0;
        @(posedge clk);

        // =================================================================
        // TEST 6: Global page — hit regardless of ASID
        // =================================================================
        $display("\n--- Test 6: Global Page ---");
        refill_en   = 1;
        refill_vpn  = 20'hFFF00; // Different set
        refill_asid = 9'h01;
        refill_ppn  = 20'hAAAAA;
        refill_r    = 1;
        refill_w    = 0;
        refill_x    = 0;
        refill_u    = 0;
        refill_g    = 1; // GLOBAL
        @(posedge clk);
        refill_en = 0;
        @(posedge clk);

        lookup_vpn  = 20'hFFF00;
        lookup_asid = 9'hFF; // Different ASID
        lookup_en   = 1;
        @(posedge clk);
        #1;
        check("Global page hits with any ASID", tlb_hit == 1'b1 && hit_ppn == 20'hAAAAA);
        lookup_en = 0;
        @(posedge clk);

        // =================================================================
        // TEST 7: SFENCE.VMA flush_all
        // =================================================================
        $display("\n--- Test 7: Flush All (SFENCE.VMA) ---");
        flush_all = 1;
        @(posedge clk);
        flush_all = 0;
        @(posedge clk);

        lookup_vpn  = 20'hFFF00;
        lookup_asid = 9'h01;
        lookup_en   = 1;
        @(posedge clk);
        #1;
        check("Miss after flush_all", tlb_hit == 1'b0);
        lookup_en = 0;
        @(posedge clk);

        // =================================================================
        // TEST 8: SFENCE.VMA flush_asid (selective)
        // =================================================================
        $display("\n--- Test 8: Flush by ASID ---");
        @(negedge clk);
        $display("[TB TIME @ %0t] Setting first refill values: VPN=00010, ASID=0A", $time);
        refill_en = 1; refill_vpn = 20'h00010; refill_asid = 9'h0A;
        refill_ppn = 20'h30000; refill_r = 1; refill_w = 1; refill_x = 0;
        refill_u = 1; refill_g = 0;

        @(negedge clk);
        $display("[TB TIME @ %0t] Setting second refill values: VPN=00020, ASID=0B", $time);
        refill_vpn = 20'h00020; refill_asid = 9'h0B;
        refill_ppn = 20'h40000;

        @(negedge clk);
        $display("[TB TIME @ %0t] Clearing refill_en", $time);
        refill_en = 0;

        @(negedge clk);
        $display("[DEBUG] Before flush: w0_val=%b, w0_vpn=%h, w0_asid=%h, w1_val=%b, w1_vpn=%h, w1_asid=%h, lru_way=%b",
                 dut.valid_w0[0], dut.tag_vpn_w0[0], dut.tag_asid_w0[0],
                 dut.valid_w1[0], dut.tag_vpn_w1[0], dut.tag_asid_w1[0], dut.lru_way);

        // Flush only ASID=0x0A
        flush_asid = 1; flush_asid_val = 9'h0A;
        @(negedge clk);
        flush_asid = 0;

        @(negedge clk);
        $display("[DEBUG] After flush: w0_val=%b, w0_vpn=%h, w0_asid=%h, w1_val=%b, w1_vpn=%h, w1_asid=%h",
                 dut.valid_w0[0], dut.tag_vpn_w0[0], dut.tag_asid_w0[0],
                 dut.valid_w1[0], dut.tag_vpn_w1[0], dut.tag_asid_w1[0]);

        // ASID=0x0A should miss, ASID=0x0B should hit
        lookup_vpn = 20'h00010; lookup_asid = 9'h0A; lookup_en = 1;
        @(posedge clk); #1;
        check("ASID=0x0A flushed (miss)", tlb_hit == 1'b0);
        
        @(negedge clk);
        lookup_en = 0;

        @(negedge clk);
        lookup_vpn = 20'h00020; lookup_asid = 9'h0B; lookup_en = 1;
        @(posedge clk); #1;
        check("ASID=0x0B NOT flushed (hit)", tlb_hit == 1'b1);

        @(negedge clk);
        lookup_en = 0;

        // =================================================================
        // TEST 9: SFENCE.VMA flush_va (selective by VPN)
        // =================================================================
        $display("\n--- Test 9: Flush by VA ---");
        // Flush the remaining entry by VPN
        @(negedge clk);
        flush_va = 1; flush_va_val = 20'h00020;
        @(negedge clk);
        flush_va = 0;

        @(negedge clk);
        lookup_vpn = 20'h00020; lookup_asid = 9'h0B; lookup_en = 1;
        @(posedge clk); #1;
        check("VA-flushed entry misses", tlb_hit == 1'b0);
        
        @(negedge clk);
        lookup_en = 0;

        // =================================================================
        // TEST 10: Permission bits preserved through refill/hit
        // =================================================================
        $display("\n--- Test 10: Permission Bits ---");
        @(negedge clk);
        refill_en = 1; refill_vpn = 20'hDEAD0; refill_asid = 9'h07;
        refill_ppn = 20'hBEEF0; refill_r = 0; refill_w = 0; refill_x = 1;
        refill_u = 1; refill_g = 1;
        @(negedge clk);
        refill_en = 0;

        @(negedge clk);
        lookup_vpn = 20'hDEAD0; lookup_asid = 9'h07; lookup_en = 1;
        @(posedge clk); #1;
        check("Permission R=0 preserved", hit_r == 1'b0);
        check("Permission W=0 preserved", hit_w == 1'b0);
        check("Permission X=1 preserved", hit_x == 1'b1);
        check("Permission U=1 preserved", hit_u == 1'b1);
        check("Permission G=1 preserved", hit_g == 1'b1);
        
        @(negedge clk);
        lookup_en = 0;
        @(posedge clk);

        // =================================================================
        // Summary
        // =================================================================
        $display("\n===========================================================");
        $display("  TLB Testbench Results");
        $display("  PASSED: %0d / %0d", pass_count, pass_count + fail_count);
        $display("  FAILED: %0d / %0d", fail_count, pass_count + fail_count);
        if (fail_count == 0)
            $display("  *** ALL TESTS PASSED ***");
        else
            $display("  *** SOME TESTS FAILED ***");
        $display("===========================================================");
        $finish;
    end

    always @(posedge clk) begin
        if (refill_en || flush_asid || flush_all || flush_va) begin
            $display("[MONITOR @ %0t] refill_en=%b, refill_vpn=%h, refill_asid=%h, lru_way=%b, flush_asid=%b, flush_asid_val=%h",
                     $time, refill_en, refill_vpn, refill_asid, dut.lru_way, flush_asid, flush_asid_val);
        end
    end

endmodule
