// =============================================================================
// Module  : permission_checker
// Project : Memory Management Unit (MMU) Design using Verilog HDL
// Author  : VLSI Design Project
// Description:
//   Combinational module that checks whether an access is permitted based on:
//   - PTE permission bits (V, R, W, X, U)
//   - Access type (Load=0, Store=1, Fetch=2)
//   - Current privilege mode (User=0, Supervisor=1)
//   Implements Sv32 permission rules as per RISC-V Privileged Specification.
//
//   PTE Bit Layout (Sv32):
//     [0] V = Valid
//     [1] R = Read
//     [2] W = Write
//     [3] X = Execute
//     [4] U = User accessible
//     [5] G = Global
//     [6] A = Accessed
//     [7] D = Dirty
// =============================================================================

`timescale 1ns/1ps

module permission_checker (
    // PTE Flags
    input  wire       pte_v,          // Valid bit
    input  wire       pte_r,          // Read permission
    input  wire       pte_w,          // Write permission
    input  wire       pte_x,          // Execute permission
    input  wire       pte_u,          // User-accessible bit

    // Access context
    input  wire [1:0] access_type,    // 00=Load, 01=Store, 10=Fetch
    input  wire       priv_mode,      // 0=User, 1=Supervisor

    // Results
    output reg        permission_ok,  // 1 = Access permitted
    output reg        page_fault,     // 1 = Page fault (invalid page or perm violation)
    output reg        access_fault    // 1 = Access fault (privilege violation)
);

    // Access type encodings
    localparam LOAD  = 2'b00;
    localparam STORE = 2'b01;
    localparam FETCH = 2'b10;

    // Privilege mode encodings
    localparam USER       = 1'b0;
    localparam SUPERVISOR = 1'b1;

    always @(*) begin
        // Default outputs
        permission_ok = 1'b0;
        page_fault    = 1'b0;
        access_fault  = 1'b0;

        // ---------------------------------------------------------------
        // Step 1: Check Valid bit
        // If V=0, the page is not mapped → Page Fault
        // ---------------------------------------------------------------
        if (!pte_v) begin
            page_fault    = 1'b1;
            permission_ok = 1'b0;

        // ---------------------------------------------------------------
        // Step 2: Privilege mode check
        // User mode can ONLY access pages with U=1
        // Supervisor mode cannot access pages with U=1 (by default)
        //   (SUM bit in sstatus not modeled here for simplicity)
        // ---------------------------------------------------------------
        end else if (priv_mode == USER && !pte_u) begin
            // User trying to access Supervisor page
            access_fault  = 1'b1;
            permission_ok = 1'b0;

        end else if (priv_mode == SUPERVISOR && pte_u) begin
            // Supervisor trying to access User page (without SUM)
            access_fault  = 1'b1;
            permission_ok = 1'b0;

        // ---------------------------------------------------------------
        // Step 3: Access type permission check
        // ---------------------------------------------------------------
        end else begin
            case (access_type)
                LOAD: begin
                    if (pte_r) begin
                        permission_ok = 1'b1;
                    end else begin
                        page_fault    = 1'b1;  // Load Page Fault
                        permission_ok = 1'b0;
                    end
                end

                STORE: begin
                    if (pte_w) begin
                        permission_ok = 1'b1;
                    end else begin
                        page_fault    = 1'b1;  // Store Page Fault
                        permission_ok = 1'b0;
                    end
                end

                FETCH: begin
                    if (pte_x) begin
                        permission_ok = 1'b1;
                    end else begin
                        page_fault    = 1'b1;  // Instruction Page Fault
                        permission_ok = 1'b0;
                    end
                end

                default: begin
                    // Reserved / invalid access type
                    access_fault  = 1'b1;
                    permission_ok = 1'b0;
                end
            endcase
        end
    end

endmodule
