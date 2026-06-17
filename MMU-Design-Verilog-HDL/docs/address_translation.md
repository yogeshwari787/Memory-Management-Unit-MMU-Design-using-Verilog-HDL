# Step-by-Step Address Translation Guide

This document explains the complete address translation process in our 16-bit beginner-friendly MMU design. It outlines the step-by-step sequence of how a Virtual Address is mapped to a Physical Address, including concrete numerical examples for hit, miss, and fault states.

---

## 1. Step-by-Step Translation Walkthrough

When the MMU receives a Virtual Address (VA) and translation is enabled:

```
Step 1: Extract VPN and Page Offset
--------------------------------------------------------------------------------
   VA [15:0] => [  VPN (VA[15:8])  |  Page Offset (VA[7:0])  ]
   - The upper 8 bits are extracted as the Virtual Page Number (VPN).
   - The lower 8 bits are extracted as the Page Offset.

Step 2: Access the Page Table
--------------------------------------------------------------------------------
   - The VPN is used as a direct index to select one of the 256 Page Table Entries.
   - selected_pte = page_table[VPN]

Step 3: Extract PTE Fields
--------------------------------------------------------------------------------
   - PPN    = selected_pte [10:3] (8 bits)
   - Read   = selected_pte [2]    (1 bit)
   - Write  = selected_pte [1]    (1 bit)
   - Valid  = selected_pte [0]    (1 bit)

Step 4: Check Validity (Valid Bit Check)
--------------------------------------------------------------------------------
   - If Valid == 0:
     - Generate a Page Fault: page_fault = 1, trans_valid = 0, paddr = 0x0000.
     - Stop translation immediately.
   - If Valid == 1:
     - Proceed to Step 5.

Step 5: Check Access Permissions (Read/Write Check)
--------------------------------------------------------------------------------
   - Compare the access type (`wr_access`) against the page permission bits:
     - Case A: Write Access requested (`wr_access == 1`) but page is read-only (`Write == 0`):
       - Generate a Protection Fault: prot_fault = 1, trans_valid = 0, paddr = 0x0000.
     - Case B: Read Access requested (`wr_access == 0`) but page is not readable (`Read == 0`):
       - Generate a Protection Fault: prot_fault = 1, trans_valid = 0, paddr = 0x0000.
     - Case C: Access permissions match:
       - Proceed to Step 6.

Step 6: Concatenate and Output Physical Address
--------------------------------------------------------------------------------
   - Combine the Physical Page Number (PPN) and the original Page Offset:
     - PA = { PPN[7:0], Page Offset[7:0] }
   - Set signals: page_fault = 0, prot_fault = 0, trans_valid = 1.
```

---

## 2. Concrete Numerical Examples

### Example 1: Valid Read Translation (Page Hit)
*   **Initial State**:
    *   Page Table Entry at index `0xAB` is configured as: `PPN = 0xCD`, `Read = 1`, `Write = 1`, `Valid = 1`.
*   **Inputs**:
    *   `vaddr` = `0xAB12`
    *   `wr_access` = `0` (Read)
    *   `enable` = `1`
*   **Sequence**:
    1.  **Decompose**: `VPN = 0xAB`, `Offset = 0x12`.
    2.  **Lookup**: Read page_table[`0xAB`] -> PTE = `{8'hCD, 1'b1, 1'b1, 1'b1}`.
    3.  **Check Valid**: Valid bit = 1 -> OK.
    4.  **Check Permissions**: Read requested, `Read` bit = 1 -> OK.
    5.  **Assemble**: Concatenate `PPN (0xCD)` and `Offset (0x12)` -> `paddr = 0xCD12`.
*   **Outputs**:
    *   `paddr = 0xCD12`
    *   `page_fault = 0`
    *   `prot_fault = 0`
    *   `trans_valid = 1`

---

### Example 2: Write Protection Violation (Protection Fault)
*   **Initial State**:
    *   Page Table Entry at index `0x33` is configured as: `PPN = 0x44`, `Read = 1`, `Write = 0` (Read-only), `Valid = 1`.
*   **Inputs**:
    *   `vaddr` = `0x3378`
    *   `wr_access` = `1` (Write)
    *   `enable` = `1`
*   **Sequence**:
    1.  **Decompose**: `VPN = 0x33`, `Offset = 0x78`.
    2.  **Lookup**: Read page_table[`0x33`] -> PTE = `{8'h44, 1'b1, 1'b0, 1'b1}`.
    3.  **Check Valid**: Valid bit = 1 -> OK.
    4.  **Check Permissions**: Write requested, but `Write` bit = 0 -> **VIOLATION!**
    5.  **Output Fault**: Set `prot_fault = 1`. Clear translation valid and physical address.
*   **Outputs**:
    *   `paddr = 0x0000`
    *   `page_fault = 0`
    *   `prot_fault = 1`
    *   `trans_valid = 0`

---

### Example 3: Unmapped Page Access (Page Fault)
*   **Initial State**:
    *   Page Table Entry at index `0xEE` is initialized to zero (`Valid = 0`).
*   **Inputs**:
    *   `vaddr` = `0xEE00`
    *   `wr_access` = `0` (Read)
    *   `enable` = `1`
*   **Sequence**:
    1.  **Decompose**: `VPN = 0xEE`, `Offset = 0x00`.
    2.  **Lookup**: Read page_table[`0xEE`] -> PTE = `{8'h00, 1'b0, 1'b0, 1'b0}`.
    3.  **Check Valid**: Valid bit = 0 -> **PAGE FAULT!**
    4.  **Output Fault**: Set `page_fault = 1`. Clear translation valid and physical address.
*   **Outputs**:
    *   `paddr = 0x0000`
    *   `page_fault = 1`
    *   `prot_fault = 0`
    *   `trans_valid = 0`
