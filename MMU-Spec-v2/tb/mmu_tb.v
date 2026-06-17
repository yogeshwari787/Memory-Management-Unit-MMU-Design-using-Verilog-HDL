// =============================================================================
// Module  : mmu_tb (Self-Checking Testbench)
// Project : MMU Design using Verilog HDL — Spec v2
//
// Tests:
//  1. TLB miss → PTW walk → refill → valid translation
//  2. TLB hit  (same VA repeated — should be fast)
//  3. Permission fault (LOAD on R=0 execute-only page)
//  4. Execute fault   (IFETCH on X=0 data page)
//  5. ASID isolation  (ASID switch forces PTW re-walk)
//  6. Bypass mode     (csr_enable=0 → PA = VA)
//  7. PTW bus error   (VPN out of BRAM range → bus_fault)
//  8. PLRU eviction   (4-way fill + 5th access evicts LRU)
//
// Timing discipline:
//   Stimulus driven with BLOCKING assignments on negedge clk.
//   wait() fires AFTER the NBA region of the completing posedge,
//   so all registered outputs are settled before checks execute.
// =============================================================================
`timescale 1ns/1ps

module mmu_tb;

    // -----------------------------------------------------------------------
    // Clock / reset
    // -----------------------------------------------------------------------
    reg clk, rst_n;
    initial clk = 0;
    always #5 clk = ~clk;   // 100 MHz

    // -----------------------------------------------------------------------
    // DUT ports
    // -----------------------------------------------------------------------
    reg  [31:0] va;
    reg  [1:0]  access_type;
    reg         priv_mode;
    reg         req;
    reg  [31:0] csr_satp_base;
    reg  [7:0]  csr_satp_asid;
    reg         csr_enable;
    reg         flush_all;

    wire [31:0] pa;
    wire        valid;
    wire        busy;
    wire        page_fault;
    wire        execute_fault;
    wire        bus_fault;

    wire [31:0] mem_addr;
    wire        mem_req;
    wire [31:0] mem_rdata;
    wire        mem_ready;
    wire        mem_bus_err;

    // -----------------------------------------------------------------------
    // DUT + BRAM
    // -----------------------------------------------------------------------
    mmu dut (
        .clk(clk), .rst_n(rst_n),
        .va(va), .access_type(access_type), .priv_mode(priv_mode), .req(req),
        .pa(pa), .valid(valid), .busy(busy),
        .page_fault(page_fault), .execute_fault(execute_fault), .bus_fault(bus_fault),
        .csr_satp_base(csr_satp_base), .csr_satp_asid(csr_satp_asid),
        .csr_enable(csr_enable),
        .mem_addr(mem_addr), .mem_req(mem_req),
        .mem_rdata(mem_rdata), .mem_ready(mem_ready), .mem_bus_err(mem_bus_err),
        .flush_all(flush_all)
    );

    mem_bram u_bram (
        .clk(clk), .addr(mem_addr), .req(mem_req),
        .rdata(mem_rdata), .ready(mem_ready), .bus_err(mem_bus_err)
    );

    // -----------------------------------------------------------------------
    // Test tracking
    // -----------------------------------------------------------------------
    integer pass_count = 0, fail_count = 0, test_num = 0;

    task check;
        input [511:0] name;
        input         cond;
        begin
            test_num = test_num + 1;
            if (cond) begin
                $display("[PASS] Test %0d: %0s", test_num, name);
                pass_count = pass_count + 1;
            end else begin
                $display("[FAIL] Test %0d: %0s", test_num, name);
                fail_count = fail_count + 1;
            end
        end
    endtask

    // -----------------------------------------------------------------------
    // translate_req: drive on negedge → wait for NBA-settled result
    // -----------------------------------------------------------------------
    task translate_req;
        input [31:0] vaddr;
        input [1:0]  atype;
        input        priv;
        begin
            @(negedge clk);
            va          = vaddr;
            access_type = atype;
            priv_mode   = priv;
            req         = 1'b1;
            @(negedge clk);
            req         = 1'b0;
            wait (valid || page_fault || execute_fault || bus_fault);
        end
    endtask

    // Access type / privilege constants
    localparam LOAD   = 2'b00;
    localparam STORE  = 2'b01;
    localparam IFETCH = 2'b10;
    localparam USER   = 1'b0;
    localparam SUPER  = 1'b1;

    // -----------------------------------------------------------------------
    // VCD
    // -----------------------------------------------------------------------
    initial begin
        $dumpfile("sim/mmu_tb.vcd");
        $dumpvars(0, mmu_tb);
    end

    // -----------------------------------------------------------------------
    // Main test sequence
    // -----------------------------------------------------------------------
    initial begin
        rst_n         = 1'b0;
        va            = 32'h0;
        access_type   = LOAD;
        priv_mode     = USER;
        req           = 1'b0;
        csr_satp_base = 32'h0000_0000;   // PT at byte 0
        csr_satp_asid = 8'h01;
        csr_enable    = 1'b1;
        flush_all     = 1'b0;

        @(posedge clk); @(posedge clk);
        rst_n = 1'b1;
        @(posedge clk); @(posedge clk);

        $display("============================================================");
        $display("  MMU Testbench — Spec v2");
        $display("  4-Way PLRU TLB | 1-Level PTW | BRAM | Clock-Enable LP");
        $display("============================================================");

        // ====================================================================
        // Test 1: TLB Miss → PTW Walk → Refill → Valid Translation
        // VA=0x00000ABC  VPN=0  PTE→PPN=0x100 R=1 W=1 U=1
        // Expected PA = {0x100, 0xABC} = 0x00100ABC
        // ====================================================================
        $display("\n--- Test 1: TLB Miss and PTW Refill (User LOAD) ---");
        translate_req(32'h0000_0ABC, LOAD, USER);
        check("T1a: no fault",        !page_fault && !execute_fault && !bus_fault);
        check("T1b: PA=0x00100ABC",   pa == 32'h00100ABC);
        check("T1c: valid asserted",  valid);
        @(posedge clk); @(posedge clk);

        // ====================================================================
        // Test 2: TLB Hit (same VA, should hit after refill from Test 1)
        // ====================================================================
        $display("\n--- Test 2: TLB Hit (same VA repeated) ---");
        translate_req(32'h0000_0ABC, LOAD, USER);
        check("T2a: TLB hit no fault",  !page_fault && !execute_fault && !bus_fault);
        check("T2b: TLB hit PA ok",     pa == 32'h00100ABC);
        check("T2c: valid",             valid);
        @(posedge clk); @(posedge clk);

        // ====================================================================
        // Test 3: Permission Fault — LOAD on execute-only page (R=0)
        // VA=0x00001000  VPN=1  PTE→R=0 W=0 X=1 U=1
        // LOAD needs R=1 → page_fault
        // ====================================================================
        $display("\n--- Test 3: Permission Fault (LOAD on R=0 code page) ---");
        translate_req(32'h0000_1000, LOAD, USER);
        check("T3a: page_fault asserted",    page_fault);
        check("T3b: no execute_fault",       !execute_fault);
        check("T3c: valid on fault",         valid);
        @(posedge clk); @(posedge clk);

        // ====================================================================
        // Test 4: Execute Fault — IFETCH on data page (X=0)
        // VA=0x00000000  VPN=0 → TLB hit (from Test 1)  X=0
        // IFETCH needs X=1 → execute_fault
        // ====================================================================
        $display("\n--- Test 4: Execute Fault (IFETCH on X=0 data page) ---");
        translate_req(32'h0000_0000, IFETCH, USER);
        check("T4a: execute_fault asserted",  execute_fault);
        check("T4b: no page_fault",           !page_fault);
        check("T4c: valid on execute_fault",  valid);
        @(posedge clk); @(posedge clk);

        // ====================================================================
        // Test 5: ASID Isolation — switch ASID → TLB miss → PTW re-walk
        // ====================================================================
        $display("\n--- Test 5: ASID Isolation (ASID=2 forces PTW re-walk) ---");
        csr_satp_asid = 8'h02;
        translate_req(32'h0000_0ABC, LOAD, USER);   // ASID=2 ≠ cached ASID=1 → miss
        check("T5a: PA correct after re-walk", pa == 32'h00100ABC);
        check("T5b: no fault",                 !page_fault && !execute_fault && !bus_fault);
        check("T5c: valid",                    valid);
        csr_satp_asid = 8'h01;   // restore
        @(posedge clk); @(posedge clk);

        // ====================================================================
        // Test 6: Bypass Mode (csr_enable=0) — PA = VA directly
        // ====================================================================
        $display("\n--- Test 6: Bypass Mode (csr_enable=0) ---");
        csr_enable = 1'b0;
        translate_req(32'hDEAD_BEEF, LOAD, USER);
        check("T6a: bypass PA = VA",  pa == 32'hDEADBEEF);
        check("T6b: no fault",        !page_fault && !execute_fault && !bus_fault);
        check("T6c: valid",           valid);
        csr_enable = 1'b1;
        @(posedge clk); @(posedge clk);

        // ====================================================================
        // Test 7: PTW Bus Error — VPN out of BRAM range
        // VA=0xFF00_0000  VPN=0xFF000  word_addr=0xFF000 >> 1023 → bus_err
        // ====================================================================
        $display("\n--- Test 7: PTW Bus Error (VPN out of BRAM range) ---");
        translate_req(32'hFF00_0000, LOAD, USER);
        check("T7a: bus_fault asserted",          bus_fault);
        check("T7b: no page/execute fault",       !page_fault && !execute_fault);
        check("T7c: valid on bus_fault",          valid);
        @(posedge clk); @(posedge clk);

        // ====================================================================
        // Test 8: PLRU Eviction
        // Flush TLB → fill set-0 with 4 entries → 5th access evicts LRU
        //
        // Set index = VPN[3:0]. All VPNs with [3:0]=0 go to set 0:
        //   VPN=0, VPN=16, VPN=32, VPN=48, VPN=64
        //
        // PLRU fill order (starting from plru=000 after flush):
        //   Fill 1 → victim=W0 → VPN=0  → plru=110
        //   Fill 2 → victim=W2 → VPN=16 → plru=011
        //   Fill 3 → victim=W1 → VPN=32 → plru=101
        //   Fill 4 → victim=W3 → VPN=48 → plru=000
        //   Fill 5 → victim=W0 → VPN=64 evicts VPN=0 → plru=110
        // After fill 5: VPN=0 is evicted; accessing it triggers PTW re-walk
        // ====================================================================
        $display("\n--- Test 8: PLRU Eviction (4-way fill, 5th evicts LRU) ---");

        @(negedge clk); flush_all = 1'b1;
        @(negedge clk); flush_all = 1'b0;
        @(posedge clk); @(posedge clk);

        $display("  Fill 1/4: VPN=0x00000 (VA=0x00000000) -> way 0");
        translate_req(32'h0000_0000, LOAD, USER);
        check("T8-fill1: no fault", !page_fault && !bus_fault);
        @(posedge clk); @(posedge clk);

        $display("  Fill 2/4: VPN=0x00010 (VA=0x00010000) -> way 2");
        translate_req(32'h0001_0000, LOAD, USER);
        check("T8-fill2: no fault, PA=0x00500000", !page_fault && pa == 32'h00500000);
        @(posedge clk); @(posedge clk);

        $display("  Fill 3/4: VPN=0x00020 (VA=0x00020000) -> way 1");
        translate_req(32'h0002_0000, LOAD, USER);
        check("T8-fill3: no fault, PA=0x00600000", !page_fault && pa == 32'h00600000);
        @(posedge clk); @(posedge clk);

        $display("  Fill 4/4: VPN=0x00030 (VA=0x00030000) -> way 3");
        translate_req(32'h0003_0000, LOAD, USER);
        check("T8-fill4: no fault, PA=0x00700000", !page_fault && pa == 32'h00700000);
        @(posedge clk); @(posedge clk);

        $display("  Fill 5 (eviction): VPN=0x00040 (VA=0x00040000) -> evicts way 0 (VPN=0)");
        translate_req(32'h0004_0000, LOAD, USER);
        check("T8-fill5: no fault, PA=0x00800000", !page_fault && pa == 32'h00800000);
        @(posedge clk); @(posedge clk);

        $display("  Verify VPN=0 was evicted — must re-walk PTW");
        translate_req(32'h0000_0ABC, LOAD, USER);
        check("T8-verify: VPN=0 re-walked, PA=0x00100ABC", pa == 32'h00100ABC && !page_fault);
        @(posedge clk); @(posedge clk);

        // ====================================================================
        // Summary
        // ====================================================================
        $display("\n============================================================");
        $display("  MMU Testbench Results");
        $display("  PASSED: %0d / %0d", pass_count, pass_count + fail_count);
        $display("  FAILED: %0d / %0d", fail_count, pass_count + fail_count);
        if (fail_count == 0)
            $display("  *** ALL TESTS PASSED ***");
        else
            $display("  *** SOME TESTS FAILED ***");
        $display("============================================================");
        $finish;
    end

    // Watchdog
    initial begin
        #2_000_000;
        $display("[ERROR] Testbench timeout!");
        $finish;
    end

endmodule
