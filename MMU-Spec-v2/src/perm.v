// =============================================================================
// Module  : perm (Permission Checker)
// Project : MMU Design using Verilog HDL — Spec v2
// Spec    : Combinational. Access types: LOAD=00, STORE=01, IFETCH=10
//           PTE flags: V=[11], R=[10], W=[9], X=[8], U=[7]
//           Privilege: 0=User, 1=Supervisor
//           Outputs: allow, page_fault, execute_fault
// =============================================================================
`timescale 1ns/1ps

module perm (
    // PTE permission flags
    input  wire        pte_v,
    input  wire        pte_r,
    input  wire        pte_w,
    input  wire        pte_x,
    input  wire        pte_u,

    // Access context
    input  wire [1:0]  access_type,    // 00=Load, 01=Store, 10=IFetch
    input  wire        priv_mode,      // 0=User, 1=Supervisor

    // Results (purely combinational)
    output reg         allow,
    output reg         page_fault,     // V=0, privilege violation, or R/W mismatch
    output reg         execute_fault   // Mapped page not executable (X=0 on IFetch)
);

localparam LOAD   = 2'b00;
localparam STORE  = 2'b01;
localparam IFETCH = 2'b10;

always @(*) begin
    allow         = 1'b0;
    page_fault    = 1'b0;
    execute_fault = 1'b0;

    if (!pte_v) begin
        page_fault = 1'b1;                           // Page not mapped
    end else if (priv_mode == 1'b0 && !pte_u) begin
        page_fault = 1'b1;                           // User→Supervisor page
    end else if (priv_mode == 1'b1 && pte_u) begin
        page_fault = 1'b1;                           // Supervisor→User page (no SUM)
    end else begin
        case (access_type)
            LOAD:   if (pte_r) allow = 1'b1; else page_fault    = 1'b1;
            STORE:  if (pte_w) allow = 1'b1; else page_fault    = 1'b1;
            IFETCH: if (pte_x) allow = 1'b1; else execute_fault = 1'b1;
            default: page_fault = 1'b1;
        endcase
    end
end

endmodule
