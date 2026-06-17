// =============================================================================
// Testbench : tb_ptw
// Project   : Memory Management Unit (MMU) Design using Verilog HDL
// Description:
//   Unit testbench for the Page Table Walker (PTW) module.
//   Tests the Sv32 two-level page table walk with BRAM-backed page tables.
//
//   Timing discipline (key fix):
//     Stimulus is driven with BLOCKING assignments on negedge clk so that
//     signals are stable BEFORE the DUT samples them at the next posedge.
//     Outputs are checked immediately after wait(ptw_done || ptw_fault),
//     which fires AFTER the NBA region of the posedge that set ptw_done,
//     guaranteeing all registered outputs are settled.
//
//   Tests covered:
//     1. Valid L1→L2 walk: VPN={0,0} → PPN=0x100 (user RW page)
//     2. Valid L1→L2 walk: VPN={0,1} → PPN=0x101 (user RX page)
//     3. Valid L1→L2 walk: VPN={0,2} → PPN=0x102 (supervisor page)
//     4. Page fault: VPN={0,3} → invalid PTE (V=0 at L2)
//     5. Valid walk through L1[1]: VPN={1,0} → PPN=0x200
//     6. Page fault: VPN={2,0} → invalid L1 entry
//     7. Permission bits correctly extracted
//
//   VCD dump: waveforms/ptw_test.vcd
// =============================================================================

`timescale 1ns/1ps

module tb_ptw;

    // -------------------------------------------------------------------------
    // Parameters
    // -------------------------------------------------------------------------
    parameter VPN_WIDTH = 20;
    parameter PPN_WIDTH = 20;
    parameter MEM_DEPTH = 4096;

    // -------------------------------------------------------------------------
    // Clock and Reset
    // -------------------------------------------------------------------------
    reg clk;
    reg rst_n;

    initial clk = 0;
    always #5 clk = ~clk; // 100 MHz (period = 10 ns)

    // -------------------------------------------------------------------------
    // DUT Signals
    // -------------------------------------------------------------------------
    reg                          ptw_req;
    reg [VPN_WIDTH-1:0]          ptw_vpn;
    reg [21:0]                   satp_ppn;

    wire                         ptw_done;
    wire                         ptw_fault;
    wire [PPN_WIDTH-1:0]         ptw_ppn;
    wire                         ptw_r, ptw_w, ptw_x, ptw_u, ptw_g;
    wire [1:0]                   ptw_fault_type;

    wire [$clog2(MEM_DEPTH)-1:0] mem_addr;
    wire                         mem_en;
    wire [31:0]                  mem_rdata;

    // -------------------------------------------------------------------------
    // DUT Instantiation
    // -------------------------------------------------------------------------
    page_table_walker #(
        .VPN_WIDTH (VPN_WIDTH),
        .PPN_WIDTH (PPN_WIDTH),
        .MEM_DEPTH (MEM_DEPTH)
    ) dut (
        .clk            (clk),
        .rst_n          (rst_n),
        .ptw_req        (ptw_req),
        .ptw_vpn        (ptw_vpn),
        .satp_ppn       (satp_ppn),
        .ptw_done       (ptw_done),
        .ptw_fault      (ptw_fault),
        .ptw_ppn        (ptw_ppn),
        .ptw_r          (ptw_r),
        .ptw_w          (ptw_w),
        .ptw_x          (ptw_x),
        .ptw_u          (ptw_u),
        .ptw_g          (ptw_g),
        .ptw_fault_type (ptw_fault_type),
        .mem_addr       (mem_addr),
        .mem_en         (mem_en),
        .mem_rdata      (mem_rdata)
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

    // -------------------------------------------------------------------------
    // do_walk task
    // -------------------------------------------------------------------------
    // Drive ptw_req on NEGEDGE so the signal is stable well before the next
    // posedge at which the DUT latches it.  After deasserting req, we spin on
    // wait(ptw_done || ptw_fault), which fires AFTER the NBA region of the
    // posedge that registered the result — so all outputs are settled and safe
    // to read immediately when the task returns.
    // -------------------------------------------------------------------------
    task do_walk;
        input [VPN_WIDTH-1:0] vpn;
        begin
            @(negedge clk);          // t = negedge: drive before next posedge
            ptw_req = 1;             // blocking: immediately visible
            ptw_vpn = vpn;
            @(negedge clk);          // one full period later: deassert
            ptw_req = 0;
            // Spin until PTW signals completion or fault via NBA update
            wait(ptw_done || ptw_fault);
            // NOTE: caller reads outputs HERE — no extra @(posedge clk) needed
        end
    endtask

    // -------------------------------------------------------------------------
    // VCD Dump
    // -------------------------------------------------------------------------
    initial begin
        $dumpfile("waveforms/ptw_test.vcd");
        $dumpvars(0, tb_ptw);
    end

    // -------------------------------------------------------------------------
    // Main Test Sequence
    // -------------------------------------------------------------------------
    initial begin
        $display("===========================================================");
        $display("  Page Table Walker (PTW) Unit Testbench — Starting");
        $display("===========================================================");

        // Initialize
        ptw_req  = 0;
        ptw_vpn  = 0;
        satp_ppn = 22'h001; // L1 table at PPN=0x001 (word addr 0x400 = 1024)
        rst_n    = 0;

        @(posedge clk);
        @(posedge clk);
        rst_n = 1;
        @(posedge clk);
        @(posedge clk);

        // =================================================================
        // TEST 1: VPN={0,0} → PPN=0x100 (user RW data page)
        // VPN[19:10]=0 (VPN1=0), VPN[9:0]=0 (VPN0=0)
        // =================================================================
        $display("\n--- Test 1: Valid Walk VPN={0,0} ---");
        do_walk(20'h00000);
        // Outputs valid immediately after wait() — NBA has settled
        check("Walk completed",    ptw_done  == 1'b1);
        check("No fault VPN={0,0}", ptw_fault == 1'b0);
        check("PPN = 0x100",       ptw_ppn   == 20'h00100);
        check("R=1 for data page", ptw_r     == 1'b1);
        check("W=1 for data page", ptw_w     == 1'b1);
        check("X=0 for data page", ptw_x     == 1'b0);
        check("U=1 for user page", ptw_u     == 1'b1);
        @(posedge clk); @(posedge clk); // advance past DONE→IDLE

        // =================================================================
        // TEST 2: VPN={0,1} → PPN=0x101 (user code page, R+X)
        // VPN[19:10]=0 (VPN1=0), VPN[9:0]=1 (VPN0=1)
        // =================================================================
        $display("\n--- Test 2: Valid Walk VPN={0,1} (Code Page) ---");
        do_walk(20'h00001);
        check("PPN = 0x101",       ptw_ppn == 20'h00101);
        check("R=1 for code page", ptw_r   == 1'b1);
        check("X=1 for code page", ptw_x   == 1'b1);
        check("W=0 for code page", ptw_w   == 1'b0);
        @(posedge clk); @(posedge clk);

        // =================================================================
        // TEST 3: VPN={0,2} → PPN=0x102 (supervisor page, U=0)
        // =================================================================
        $display("\n--- Test 3: Valid Walk VPN={0,2} (Supervisor Page) ---");
        do_walk(20'h00002);
        check("PPN = 0x102",          ptw_ppn == 20'h00102);
        check("U=0 for S-page",       ptw_u   == 1'b0);
        check("No fault",             ptw_fault == 1'b0);
        @(posedge clk); @(posedge clk);

        // =================================================================
        // TEST 4: VPN={0,3} → Page Fault (V=0 at L2)
        // =================================================================
        $display("\n--- Test 4: Page Fault VPN={0,3} ---");
        do_walk(20'h00003);
        check("Fault raised",              ptw_fault == 1'b1);
        check("Done asserted on fault",    ptw_done  == 1'b1);
        @(posedge clk); @(posedge clk);

        // =================================================================
        // TEST 5: VPN={1,0} → PPN=0x200 (through L1[1])
        // VPN[19:10]=1 (VPN1=1), VPN[9:0]=0 (VPN0=0)
        // Full VPN = {10'b0000000001, 10'b0000000000} = 20'h00400
        // =================================================================
        $display("\n--- Test 5: Valid Walk VPN={1,0} ---");
        do_walk(20'h00400);
        check("PPN = 0x200",  ptw_ppn   == 20'h00200);
        check("No fault",     ptw_fault == 1'b0);
        check("Walk done",    ptw_done  == 1'b1);
        @(posedge clk); @(posedge clk);

        // =================================================================
        // TEST 6: VPN={2,0} → Page Fault (L1[2] = 0, invalid)
        // Full VPN = {10'b0000000010, 10'b0000000000} = 20'h00800
        // =================================================================
        $display("\n--- Test 6: Page Fault at L1 (VPN={2,0}) ---");
        do_walk(20'h00800);
        check("Fault at L1 level", ptw_fault == 1'b1);
        check("Done asserted",     ptw_done  == 1'b1);
        @(posedge clk); @(posedge clk);

        // =================================================================
        // TEST 7: Re-verify permission bits on VPN={0,0}
        // =================================================================
        $display("\n--- Test 7: Permission Bits Verification ---");
        do_walk(20'h00000);
        check("R permission", ptw_r == 1'b1);
        check("W permission", ptw_w == 1'b1);
        check("X=0 (no exec)", ptw_x == 1'b0);
        check("U permission", ptw_u == 1'b1);
        @(posedge clk); @(posedge clk);

        // =================================================================
        // Summary
        // =================================================================
        $display("\n===========================================================");
        $display("  PTW Testbench Results");
        $display("  PASSED: %0d / %0d", pass_count, pass_count + fail_count);
        $display("  FAILED: %0d / %0d", fail_count, pass_count + fail_count);
        if (fail_count == 0)
            $display("  *** ALL TESTS PASSED ***");
        else
            $display("  *** SOME TESTS FAILED ***");
        $display("===========================================================");
        $finish;
    end

    // Timeout watchdog
    initial begin
        #200000;
        $display("[ERROR] Testbench timeout!");
        $finish;
    end

endmodule
