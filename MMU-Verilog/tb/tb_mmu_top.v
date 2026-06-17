// =============================================================================
// Testbench : tb_mmu_top
// Project   : Memory Management Unit (MMU) Design using Verilog HDL
// Description:
//   Top-level self-checking testbench for the complete MMU.
//   Exercises the full translation pipeline: TLB lookup → PTW → refill →
//   permission check → PA output / fault.
//
//   Timing discipline (key fix):
//     cpu_req is driven with BLOCKING assignments on negedge clk so the DUT
//     samples a stable value at the next posedge.  After deasserting the
//     request, we spin on wait(mmu_valid || mmu_page_fault || mmu_access_fault)
//     which fires AFTER the NBA region of the cycle that registered the result.
//     Outputs are read IMMEDIATELY when the task returns — safe and settled.
//
//   Tests covered:
//     1.  TLB miss → PTW → valid translation (user load) → PA output
//     2.  TLB hit (same VA again, should be faster — TLB was refilled)
//     3.  User load on user page (permission OK)
//     4.  User store on read-only code page → Page Fault
//     5.  User fetch on code page → OK (X=1)
//     6.  User fetch on data page → Page Fault (X=0)
//     7.  Supervisor load on supervisor page → OK
//     8.  User load on supervisor page → Access Fault (U=0)
//     9.  Access to invalid page (V=0) → Page Fault via PTW
//    10.  SFENCE.VMA flush → subsequent miss → PTW re-walk
//    11.  Multiple translations to different VPNs
//    12.  Page offset preservation (PA[11:0] = VA[11:0])
//
//   VCD dump: waveforms/mmu_top_test.vcd
// =============================================================================

`timescale 1ns/1ps

module tb_mmu_top;

    // -------------------------------------------------------------------------
    // Parameters
    // -------------------------------------------------------------------------
    parameter NUM_SETS   = 16;
    parameter WAYS       = 2;
    parameter VPN_WIDTH  = 20;
    parameter PPN_WIDTH  = 20;
    parameter ASID_WIDTH = 9;
    parameter MEM_DEPTH  = 4096;

    // Access type encodings
    localparam LOAD  = 2'b00;
    localparam STORE = 2'b01;
    localparam FETCH = 2'b10;

    // Privilege modes
    localparam USER       = 1'b0;
    localparam SUPERVISOR = 1'b1;

    // -------------------------------------------------------------------------
    // Clock and Reset
    // -------------------------------------------------------------------------
    reg clk;
    reg rst_n;

    initial clk = 0;
    always #5 clk = ~clk; // 100 MHz (10 ns period)

    // -------------------------------------------------------------------------
    // DUT Signals
    // -------------------------------------------------------------------------
    reg [31:0]              cpu_vaddr;
    reg [1:0]               cpu_access_type;
    reg                     cpu_priv_mode;
    reg [ASID_WIDTH-1:0]    cpu_asid;
    reg [21:0]              cpu_satp_ppn;
    reg                     cpu_req;

    wire [31:0]             cpu_paddr;
    wire                    mmu_valid;
    wire                    mmu_busy;
    wire                    mmu_page_fault;
    wire                    mmu_access_fault;

    reg                     sfence_vma;
    reg                     sfence_asid_en;
    reg [ASID_WIDTH-1:0]    sfence_asid_val;
    reg                     sfence_va_en;
    reg [VPN_WIDTH-1:0]     sfence_va_val;

    // -------------------------------------------------------------------------
    // DUT Instantiation
    // -------------------------------------------------------------------------
    mmu_top #(
        .NUM_SETS  (NUM_SETS),
        .WAYS      (WAYS),
        .VPN_WIDTH (VPN_WIDTH),
        .PPN_WIDTH (PPN_WIDTH),
        .ASID_WIDTH(ASID_WIDTH),
        .MEM_DEPTH (MEM_DEPTH)
    ) dut (
        .clk              (clk),
        .rst_n            (rst_n),
        .cpu_vaddr        (cpu_vaddr),
        .cpu_access_type  (cpu_access_type),
        .cpu_priv_mode    (cpu_priv_mode),
        .cpu_asid         (cpu_asid),
        .cpu_satp_ppn     (cpu_satp_ppn),
        .cpu_req          (cpu_req),
        .cpu_paddr        (cpu_paddr),
        .mmu_valid        (mmu_valid),
        .mmu_busy         (mmu_busy),
        .mmu_page_fault   (mmu_page_fault),
        .mmu_access_fault (mmu_access_fault),
        .sfence_vma       (sfence_vma),
        .sfence_asid_en   (sfence_asid_en),
        .sfence_asid_val  (sfence_asid_val),
        .sfence_va_en     (sfence_va_en),
        .sfence_va_val    (sfence_va_val)
    );

    // -------------------------------------------------------------------------
    // Test tracking
    // -------------------------------------------------------------------------
    integer pass_count = 0;
    integer fail_count = 0;
    integer test_num   = 0;

    task check;
        input [511:0] test_name;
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
    // translate task
    // -------------------------------------------------------------------------
    // Drive cpu_req on NEGEDGE (blocking) so that the DUT sees a stable value
    // at the posedge.  After deasserting the request, spin on
    // wait(mmu_valid || mmu_page_fault || mmu_access_fault) which fires AFTER
    // the NBA region — all registered outputs are settled when the task returns.
    // -------------------------------------------------------------------------
    task translate;
        input [31:0] vaddr;
        input [1:0]  access;
        input        priv;
        begin
            @(negedge clk);               // drive before posedge
            cpu_vaddr       = vaddr;      // blocking — immediately visible
            cpu_access_type = access;
            cpu_priv_mode   = priv;
            cpu_req         = 1;
            @(negedge clk);               // hold req for one posedge
            cpu_req         = 0;
            // Spin until MMU signals result (fires after NBA update)
            wait(mmu_valid || mmu_page_fault || mmu_access_fault);
            // Outputs are now settled — caller checks them immediately
        end
    endtask

    // -------------------------------------------------------------------------
    // VCD Dump
    // -------------------------------------------------------------------------
    initial begin
        $dumpfile("waveforms/mmu_top_test.vcd");
        $dumpvars(0, tb_mmu_top);
    end

    // -------------------------------------------------------------------------
    // Main Test Sequence
    // -------------------------------------------------------------------------
    initial begin
        $display("================================================================");
        $display("  MMU Top-Level Testbench — Starting");
        $display("  Sv32 MMU: 2-Way Set-Associative TLB, 2-Level PTW");
        $display("================================================================");

        // Initialize all inputs
        cpu_vaddr       = 32'h0;
        cpu_access_type = LOAD;
        cpu_priv_mode   = USER;
        cpu_asid        = 9'h01;
        cpu_satp_ppn    = 22'h001; // L1 page table at PPN=0x001
        cpu_req         = 0;
        sfence_vma      = 0;
        sfence_asid_en  = 0;
        sfence_asid_val = 0;
        sfence_va_en    = 0;
        sfence_va_val   = 0;
        rst_n           = 0;

        // Reset sequence
        @(posedge clk);
        @(posedge clk);
        rst_n = 1;
        @(posedge clk);
        @(posedge clk);

        // =================================================================
        // TEST 1: TLB Miss → PTW Walk → Valid Translation (User Load)
        // VA = 0x00000ABC → VPN={0,0}, offset=0xABC
        // Expected: PPN=0x100, PA = {0x100, 0xABC} = 0x00100ABC
        // =================================================================
        $display("\n--- Test 1: TLB Miss -> PTW -> Valid User Load ---");
        translate(32'h00000ABC, LOAD, USER);
        // wait() fired — outputs settled
        check("Valid translation (no fault)", mmu_page_fault == 0 && mmu_access_fault == 0);
        check("PA = 0x00100ABC",              cpu_paddr == 32'h00100ABC);
        check("mmu_valid asserted",           mmu_valid == 1'b1);
        @(posedge clk); @(posedge clk);

        // =================================================================
        // TEST 2: TLB Hit (same VA, TLB was refilled in Test 1)
        // =================================================================
        $display("\n--- Test 2: TLB Hit (Repeated Access) ---");
        translate(32'h00000ABC, LOAD, USER);
        check("TLB hit - valid translation", mmu_valid == 1'b1);
        check("PA still 0x00100ABC",         cpu_paddr == 32'h00100ABC);
        @(posedge clk); @(posedge clk);

        // =================================================================
        // TEST 3: User Load on User Data Page (R=1, U=1) → OK
        // VA = 0x00000000 → VPN={0,0} → PPN=0x100
        // =================================================================
        $display("\n--- Test 3: User Load on User Page ---");
        translate(32'h00000000, LOAD, USER);
        check("User load permitted", mmu_valid == 1'b1 && !mmu_page_fault && !mmu_access_fault);
        @(posedge clk); @(posedge clk);

        // =================================================================
        // TEST 4: User Store on Code Page (W=0) → Page Fault
        // VA = 0x00001000 → VPN={0,1} → PPN=0x101 (R=1,W=0,X=1,U=1)
        // =================================================================
        $display("\n--- Test 4: User Store on Read-Only Code Page ---");
        translate(32'h00001000, STORE, USER);
        check("Store on code page → page fault", mmu_page_fault == 1'b1);
        @(posedge clk); @(posedge clk);

        // =================================================================
        // TEST 5: User Fetch on Code Page (X=1) → OK
        // =================================================================
        $display("\n--- Test 5: User Fetch on Code Page ---");
        translate(32'h00001000, FETCH, USER);
        check("Fetch on code page → valid", mmu_valid == 1'b1);
        check("PA for code page",           cpu_paddr == 32'h00101000);
        @(posedge clk); @(posedge clk);

        // =================================================================
        // TEST 6: User Fetch on Data Page (X=0) → Page Fault
        // VA = 0x00000000 → VPN={0,0} → PPN=0x100 (R=1,W=1,X=0)
        // =================================================================
        $display("\n--- Test 6: User Fetch on Data Page (No Execute) ---");
        translate(32'h00000000, FETCH, USER);
        check("Fetch on data page → page fault", mmu_page_fault == 1'b1);
        @(posedge clk); @(posedge clk);

        // =================================================================
        // TEST 7: Supervisor Load on Supervisor Page (U=0) → OK
        // VA = 0x00002000 → VPN={0,2} → PPN=0x102 (R=1,W=1,X=0,U=0)
        // =================================================================
        $display("\n--- Test 7: Supervisor Load on Supervisor Page ---");
        translate(32'h00002000, LOAD, SUPERVISOR);
        check("Supervisor load on S-page → valid", mmu_valid == 1'b1);
        check("PA for supervisor page",             cpu_paddr == 32'h00102000);
        @(posedge clk); @(posedge clk);

        // =================================================================
        // TEST 8: User Load on Supervisor Page (U=0) → Access Fault
        // =================================================================
        $display("\n--- Test 8: User Load on Supervisor Page ---");
        translate(32'h00002000, LOAD, USER);
        check("User on S-page → access fault", mmu_access_fault == 1'b1);
        @(posedge clk); @(posedge clk);

        // =================================================================
        // TEST 9: Access to Invalid Page (V=0) → Page Fault via PTW
        // VA = 0x00003000 → VPN={0,3} → L2 PTE has V=0
        // =================================================================
        $display("\n--- Test 9: Access to Invalid Page ---");
        translate(32'h00003000, LOAD, USER);
        check("Invalid page → page fault", mmu_page_fault == 1'b1);
        @(posedge clk); @(posedge clk);

        // =================================================================
        // TEST 10: SFENCE.VMA Flush → Subsequent Miss → PTW Re-Walk
        // =================================================================
        $display("\n--- Test 10: SFENCE.VMA Flush + Re-Walk ---");
        // Flush all TLB entries (drive on negedge so posedge sees it)
        @(negedge clk);
        sfence_vma = 1;
        @(negedge clk);
        sfence_vma = 0;
        @(posedge clk); @(posedge clk); // settle

        // Access same VA → TLB miss → PTW re-walk
        translate(32'h00000ABC, LOAD, USER);
        check("Post-flush re-walk succeeds",  mmu_valid == 1'b1);
        check("PA correct after re-walk",     cpu_paddr == 32'h00100ABC);
        @(posedge clk); @(posedge clk);

        // =================================================================
        // TEST 11: Translation Through L1[1] — Different L1 Path
        // VA = 0x00400000 → VPN={1,0} → PPN=0x200
        // VPN = {10'd1, 10'd0} = 20'h00400
        // =================================================================
        $display("\n--- Test 11: Walk Through L1[1] ---");
        translate(32'h00400000, LOAD, USER);
        check("L1[1] walk succeeds", mmu_valid == 1'b1);
        check("PA = 0x00200000",     cpu_paddr == 32'h00200000);
        @(posedge clk); @(posedge clk);

        // =================================================================
        // TEST 12: Page Offset Preservation
        // VA = 0x00000FFF → offset = 0xFFF
        // PA should be 0x00100FFF
        // =================================================================
        $display("\n--- Test 12: Page Offset Preservation ---");
        translate(32'h00000FFF, LOAD, USER);
        check("Offset preserved (0xFFF)", cpu_paddr[11:0] == 12'hFFF);
        check("PA = 0x00100FFF",          cpu_paddr == 32'h00100FFF);
        @(posedge clk); @(posedge clk);

        // =================================================================
        // Summary
        // =================================================================
        $display("\n================================================================");
        $display("  MMU Top-Level Testbench Results");
        $display("  PASSED: %0d / %0d", pass_count, pass_count + fail_count);
        $display("  FAILED: %0d / %0d", fail_count, pass_count + fail_count);
        if (fail_count == 0)
            $display("  *** ALL TESTS PASSED ***");
        else
            $display("  *** SOME TESTS FAILED ***");
        $display("================================================================");
        $finish;
    end

    // Timeout watchdog (300 us — enough for multiple PTW walks)
    initial begin
        #300000;
        $display("[ERROR] Testbench timeout after 300 us!");
        $finish;
    end

endmodule
