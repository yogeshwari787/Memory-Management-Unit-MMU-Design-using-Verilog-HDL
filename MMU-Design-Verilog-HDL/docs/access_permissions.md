# Memory Protection & Access Permissions

This document explains the permission checking logic implemented in the beginner-friendly MMU design. It shows how the hardware validates access types against the page permissions to protect system memory.

---

## 1. Access Types & Permissions

Every memory transaction initiated by a CPU or system master has an associated **access type**:
*   **Read Access (`wr_access = 0`)**: The CPU wants to fetch an instruction or load a data word from memory.
*   **Write Access (`wr_access = 1`)**: The CPU wants to store a data word to memory.

The MMU verifies this access type against the **Read (R)** and **Write (W)** permission flags configured in the Page Table Entry (PTE) for that virtual page.

---

## 2. Permission Validation Matrix

The table below shows the translation outputs for every combination of page status, permission, and access type:

| PTE Valid (`V`) | PTE Read (`R`) | PTE Write (`W`) | Access Type (`wr_access`) | `page_fault` | `prot_fault` | `trans_valid` | Action Taken |
| :---: | :---: | :---: | :---: | :---: | :---: | :---: | :--- |
| **0** | X | X | X (Read/Write) | **1** | **0** | **0** | **Page Fault**: The page is not mapped. Output address is zeroed. |
| **1** | **0** | **0** | 0 (Read) | **0** | **1** | **0** | **Protection Fault**: Page is write-only/no-access. Read blocked. |
| **1** | **0** | **0** | 1 (Write) | **0** | **1** | **0** | **Protection Fault**: Page is write-only/no-access. Write blocked. |
| **1** | **1** | **0** | 0 (Read) | **0** | **0** | **1** | **Success**: Page is read-only. Physical address generated. |
| **1** | **1** | **0** | 1 (Write) | **0** | **1** | **0** | **Protection Fault**: Page is read-only. Write blocked. |
| **1** | **0** | **1** | 0 (Read) | **0** | **1** | **0** | **Protection Fault**: Page is write-only. Read blocked. |
| **1** | **0** | **1** | 1 (Write) | **0** | **0** | **1** | **Success**: Page is write-only. Physical address generated. |
| **1** | **1** | **1** | 0 (Read) | **0** | **0** | **1** | **Success**: Full access allowed. Physical address generated. |
| **1** | **1** | **1** | 1 (Write) | **0** | **0** | **1** | **Success**: Full access allowed. Physical address generated. |

*X = Don't Care*

---

## 3. Why Memory Protection Matters

Memory protection is the cornerstone of stable, secure computer architecture:

1.  **Preventing Software Crashes**: In operating systems, if a user program has a wild pointer (e.g., trying to write to address `0x0000` or code segment), the MMU intercepts this and asserts a `prot_fault` (Access Violation / Segmentation Fault). This allows the OS to terminate the offending program safely without crashing the whole machine.
2.  **Read-Only Code Segments**: Executable code pages are marked as Read-Only (`R=1, W=0`). This prevents programs from accidentally overwriting their own instruction codes or malicious code injection attacks (e.g. buffer overflows attempting to write executable payloads into memory).
3.  **Kernel/User Isolation**: In advanced systems, the MMU also has supervisor/user privileges to make sure user programs cannot read or write kernel data spaces.
