# Page Table Design

## Overview

This document explains the page table memory organization used in the MMU design, implementing the RISC-V **Sv32** (Supervisor Virtual 32-bit) paging scheme.

---

## Sv32 Page Table Structure

### Hierarchical Organization

Sv32 uses a **two-level radix tree** page table:

```
                    ┌──────────────────────────┐
                    │       satp CSR            │
                    │  MODE[31] = 1 (Sv32)     │
                    │  ASID[30:22] = 9 bits    │
                    │  PPN[21:0] = 22 bits     │──── Base of L1 table
                    └────────────┬─────────────┘
                                 │
                    ┌────────────▼─────────────┐
                    │  Level-1 Page Table       │
                    │  1024 entries × 4 bytes   │
                    │  = 4 KB (one page)        │
                    │                           │
                    │  [0] → PTE (pointer/leaf) │
                    │  [1] → PTE (pointer/leaf) │
                    │  [2] → PTE (pointer/leaf) │
                    │  ...                      │
                    │  [1023] → PTE             │
                    └──┬──────────┬─────────────┘
                       │          │
              VPN[1]=0 │          │ VPN[1]=1
                       │          │
          ┌────────────▼──┐  ┌────▼───────────────┐
          │ Level-2 PT #0  │  │ Level-2 PT #1      │
          │ 1024 entries   │  │ 1024 entries        │
          │                │  │                     │
          │ [0]→PPN=0x100  │  │ [0]→PPN=0x200      │
          │ [1]→PPN=0x101  │  │ [1]→(invalid)      │
          │ [2]→PPN=0x102  │  │ ...                 │
          │ [3]→(invalid)  │  │                     │
          └────────────────┘  └─────────────────────┘
```

### Key Numbers

| Parameter | Value | Calculation |
|---|---|---|
| Virtual Address | 32 bits | Given |
| Page Size | 4 KB | 2^12 = 4096 bytes |
| Page Offset | 12 bits | log2(4096) |
| VPN total | 20 bits | 32 - 12 |
| VPN levels | 2 | VPN[1] (10 bits) + VPN[0] (10 bits) |
| Entries per table | 1024 | 2^10 |
| PTE size | 4 bytes | 32 bits |
| Table size | 4 KB | 1024 × 4 = 4096 bytes = 1 page |
| Max virtual pages | 2^20 | 1,048,576 pages |
| Max physical pages | 2^20 | 1,048,576 pages (in this design) |
| Total virtual memory | 4 GB | 2^32 bytes |
| Superpage size | 4 MB | 2^22 bytes (VPN[1] leaf) |

---

## PTE Format (32-bit Sv32)

```
Bit Position:  31              12 11 10  9  8  7  6  5  4  3  2  1  0
              ┌──────────────────┬─────┬──┬──┬──┬──┬──┬──┬──┬──┬──┬──┐
              │    PPN[19:0]     │ RSW │ D│ A│ G│ U│ X│ W│ R│ V│
              │   20 bits        │ 2b  │1b│1b│1b│1b│1b│1b│1b│1b│
              └──────────────────┴─────┴──┴──┴──┴──┴──┴──┴──┴──┘
```

### Bit Descriptions

| Bit | Name | Full Name | Description |
|---|---|---|---|
| 0 | V | Valid | 1 = PTE is valid, 0 = PTE is invalid (page fault) |
| 1 | R | Read | 1 = Page is readable |
| 2 | W | Write | 1 = Page is writable |
| 3 | X | Execute | 1 = Page is executable |
| 4 | U | User | 1 = User mode can access, 0 = Supervisor only |
| 5 | G | Global | 1 = Global mapping (not flushed on ASID change) |
| 6 | A | Accessed | 1 = Page has been accessed (set by hardware) |
| 7 | D | Dirty | 1 = Page has been written (set by hardware) |
| 9:8 | RSW | Reserved | Reserved for software use |
| 31:12 | PPN | Physical Page # | Points to physical frame or next-level table |

### PTE Type Classification

| R | W | X | Type | Meaning |
|---|---|---|---|---|
| 0 | 0 | 0 | Pointer | Points to next-level page table |
| 1 | 0 | 0 | Leaf | Read-only data page |
| 1 | 1 | 0 | Leaf | Read-write data page |
| 0 | 0 | 1 | Leaf | Execute-only code page |
| 1 | 0 | 1 | Leaf | Read-execute code page |
| 1 | 1 | 1 | Leaf | Read-write-execute page |
| 0 | 1 | 0 | Reserved | Invalid (page fault) |
| 0 | 1 | 1 | Reserved | Invalid (page fault) |

---

## Page Table Memory (BRAM) Layout

In this design, the page table is stored in a 4096-word × 32-bit BRAM inside the PTW module.

### Memory Map

```
Word Addr   Byte Addr    Usage
─────────   ─────────    ────────────────────────────────────
0x000       0x0000       Unused (PPN=0 is reserved)
...
0x400       0x1000       L1 Page Table (satp.PPN=0x001)
  [0x400]   0x1000         L1[0]: PPN=0x002, V=1 (→ L2 at PPN=0x002)
  [0x401]   0x1004         L1[1]: PPN=0x003, V=1 (→ L2 at PPN=0x003)
  [0x402-0x7FF]              L1[2-1023]: Invalid (V=0)
...
0x800       0x2000       L2 Table for VPN[1]=0 (PPN=0x002)
  [0x800]   0x2000         L2[0]: PPN=0x100, R=1,W=1,U=1,V=1  (user data)
  [0x801]   0x2004         L2[1]: PPN=0x101, R=1,X=1,U=1,V=1  (user code)
  [0x802]   0x2008         L2[2]: PPN=0x102, R=1,W=1,U=0,V=1  (supervisor)
  [0x803]   0x200C         L2[3]: V=0                           (invalid)
...
0xC00       0x3000       L2 Table for VPN[1]=1 (PPN=0x003)
  [0xC00]   0x3000         L2[0]: PPN=0x200, R=1,W=1,U=1,V=1  (user data)
```

### Pre-loaded Mappings Summary

| Virtual Page (VPN) | Physical Page (PPN) | Permissions | Access |
|---|---|---|---|
| {0, 0} = 0x00000 | 0x00100 | R+W, User | Data page |
| {0, 1} = 0x00001 | 0x00101 | R+X, User | Code page |
| {0, 2} = 0x00002 | 0x00102 | R+W, Supervisor | Kernel data |
| {0, 3} = 0x00003 | — | Invalid (V=0) | Page fault |
| {1, 0} = 0x00400 | 0x00200 | R+W, User | Data page |

---

## Valid vs Invalid Page Logic

### Valid Page (V=1)
```verilog
// A valid PTE has V bit set AND is either a leaf or a valid pointer
// Leaf PTE: V=1 AND (R=1 OR X=1) → contains final PPN
// Pointer PTE: V=1 AND R=0 AND X=0 → points to next level

if (pte[0] == 1'b1) begin
    // PTE is valid
    if (pte[1] | pte[3]) begin
        // R=1 or X=1 → LEAF PTE → contains physical mapping
        final_ppn = pte[31:12];
    end else begin
        // R=0 and X=0 → POINTER PTE → walk deeper
        next_table_base = pte[31:12];
    end
end
```

### Invalid Page (V=0)
```verilog
// Invalid PTE → the page is NOT mapped
// OS must handle: either load from swap (demand paging) or kill process

if (pte[0] == 1'b0) begin
    // V=0 → PAGE FAULT
    page_fault = 1'b1;
    // The OS will:
    // 1. Check if the VA is in a valid memory region
    // 2. If yes: allocate frame, fill PTE, retry instruction
    // 3. If no: segmentation fault (kill process)
end
```

---

## Page Size: Why 4 KB?

| Consideration | Small Pages (e.g., 1 KB) | 4 KB (Standard) | Large Pages (e.g., 2 MB) |
|---|---|---|---|
| Internal Fragmentation | Low | Moderate | High |
| Page Table Size | Very large | Moderate | Small |
| TLB Coverage | Low | Moderate | High |
| I/O Efficiency | Poor | Good | Excellent |
| Industry Standard | ✗ | ✓ | ✓ (Hugepages) |

4 KB is the **universal standard** across x86, ARM, RISC-V, and MIPS architectures because it balances internal fragmentation against TLB efficiency.

---
*This document is part of the MMU Design using Verilog HDL project.*
