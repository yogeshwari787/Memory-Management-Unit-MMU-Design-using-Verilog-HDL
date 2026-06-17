# Address Translation — Sv32 Two-Level Page Table Walk

## Overview

This document explains the complete virtual-to-physical address translation process implemented in this MMU, based on the **RISC-V Sv32** paging scheme.

---

## Sv32 Address Format

### Virtual Address (32 bits)
```
 31        22 21        12 11            0
┌────────────┬────────────┬──────────────┐
│  VPN[1]    │  VPN[0]    │  Page Offset │
│  10 bits   │  10 bits   │  12 bits     │
└────────────┴────────────┴──────────────┘
     │             │              │
     │             │              └── Byte within 4 KB page (unchanged)
     │             └── Index into Level-2 page table (1024 entries)
     └── Index into Level-1 page table (1024 entries)
```

### Physical Address (34 bits in spec, 32 bits in this design)
```
 31                          12 11            0
┌──────────────────────────────┬──────────────┐
│         PPN[19:0]            │  Page Offset │
│         20 bits              │  12 bits     │
└──────────────────────────────┴──────────────┘
```

### Page Table Entry — PTE (32 bits)
```
 31                   10 9  8  7  6  5  4  3  2  1  0
┌───────────────────────┬────┬──┬──┬──┬──┬──┬──┬──┬──┐
│      PPN[19:0]        │RSW │D │A │G │U │X │W │R │V │
│      20 bits          │ 2b │1b│1b│1b│1b│1b│1b│1b│1b│
└───────────────────────┴────┴──┴──┴──┴──┴──┴──┴──┴──┘

V = Valid          — PTE is valid (mapped to a page or next-level table)
R = Read           — Page is readable
W = Write          — Page is writable
X = Execute        — Page is executable
U = User           — Page is accessible from User mode
G = Global         — Mapping exists in all address spaces (not flushed by ASID)
A = Accessed       — Page has been read (set by hardware)
D = Dirty          — Page has been written (set by hardware)
RSW = Reserved     — For OS use (2 bits)
PPN = Physical Page Number — Points to physical frame or next-level table
```

---

## Translation Algorithm (Step by Step)

### Step 1: Extract Fields from Virtual Address

```
VA = 32'h00001ABC  (example)

VPN[1] = VA[31:22] = 10'b0000000000 = 0    → L1 index
VPN[0] = VA[21:12] = 10'b0000000001 = 1    → L2 index  
Offset = VA[11:0]  = 12'hABC = 2748        → Byte within page
```

### Step 2: Level-1 Page Table Lookup

The OS stores the base address of the Level-1 page table in the `satp` CSR register.

```
satp.PPN = 22'h001  (Level-1 table at physical page 0x001)

L1 Base Address = satp.PPN × 4096 = 0x001 × 0x1000 = 0x00001000
L1 Entry Address = L1_Base + VPN[1] × 4
                 = 0x00001000 + 0 × 4
                 = 0x00001000

BRAM word address = 0x00001000 >> 2 = 0x00000400 = 1024
```

The PTW reads the PTE at BRAM address 1024:
```
L1_PTE = page_table_mem[1024] = {PPN=0x00002, RSW=00, D=0, A=0, G=0, U=0, X=0, W=0, R=0, V=1}
```

### Step 3: Check L1 PTE

```
Is V=1?    → YES (page table pointer is valid)
Is it a leaf? → R=0, X=0 → R|X = 0 → NOT a leaf
               This is a POINTER to the Level-2 page table
```

### Step 4: Level-2 Page Table Lookup

```
L2 Base Address = L1_PTE.PPN × 4096 = 0x00002 × 0x1000 = 0x00002000
L2 Entry Address = L2_Base + VPN[0] × 4
                 = 0x00002000 + 1 × 4
                 = 0x00002004

BRAM word address = 0x00002004 >> 2 = 0x00000801 = 2049
```

The PTW reads:
```
L2_PTE = page_table_mem[2049] = {PPN=0x00101, RSW=00, D=0, A=0, G=0, U=1, X=1, W=0, R=1, V=1}
```

### Step 5: Check L2 PTE

```
Is V=1?    → YES (valid)
Is it a leaf? → R=1, X=1 → R|X = 1 → YES, this is a LEAF PTE
```

### Step 6: Extract Physical Address

```
PPN = L2_PTE[31:12] = 20'h00101

Physical Address = {PPN, Offset}
                 = {20'h00101, 12'hABC}
                 = 32'h00101ABC
```

### Step 7: Permission Check

```
Access Type: FETCH (instruction fetch)
Privilege:   User mode

PTE.X = 1 → Execute permission: GRANTED ✓
PTE.U = 1 → User accessible:    GRANTED ✓
PTE.V = 1 → Valid:               GRANTED ✓

Result: permission_ok = 1, page_fault = 0, access_fault = 0
```

---

## Complete Walk Diagram

```
  CPU: VA = 0x00001ABC
       Access = FETCH, Mode = User, ASID = 1

  ──────────────────────────────────────────────────────
  STEP 1: TLB Lookup
  ──────────────────────────────────────────────────────
  VPN = VA[31:12] = 20'h00001
  TLB set = VPN[3:0] = 4'h1
  TLB tag = VPN[19:4] = 16'h0000

  Check Way 0: valid? tag match? ASID match?
  Check Way 1: valid? tag match? ASID match?

  Result: MISS (TLB is cold)

  ──────────────────────────────────────────────────────
  STEP 2: Page Table Walk (PTW)
  ──────────────────────────────────────────────────────
  VPN[1] = 10'd0,  VPN[0] = 10'd1
  satp.PPN = 22'h001

  L1 read: BRAM[{satp_ppn[9:0], VPN[1]}] = BRAM[{10'h001, 10'd0}]
         = BRAM[1024] → PTE = {PPN=0x002, V=1, leaf=0} → POINTER

  L2 read: BRAM[{L1.PPN[9:0], VPN[0]}] = BRAM[{10'h002, 10'd1}]
         = BRAM[2049] → PTE = {PPN=0x101, V=1, R=1, X=1, U=1} → LEAF

  ──────────────────────────────────────────────────────
  STEP 3: TLB Refill
  ──────────────────────────────────────────────────────
  Install: set=1, tag=0x0000, ASID=1, PPN=0x101
           R=1, W=0, X=1, U=1, G=0
  Way selected: LRU way for set 1

  ──────────────────────────────────────────────────────
  STEP 4: Permission Check
  ──────────────────────────────────────────────────────
  Access=FETCH → Need X=1 → X=1 ✓
  Mode=User   → Need U=1 → U=1 ✓
  Valid       → Need V=1 → V=1 ✓

  permission_ok = 1

  ──────────────────────────────────────────────────────
  STEP 5: Output
  ──────────────────────────────────────────────────────
  PA = {PPN, Offset} = {20'h00101, 12'hABC} = 32'h00101ABC
  mmu_valid = 1
```

---

## Page Table Memory Layout (Pre-loaded in BRAM)

```
Word Address    Content                  Meaning
────────────    ──────────────────────   ──────────────────────────
1024 (0x400)    PPN=0x002, V=1           L1[0] → points to L2 at PPN=0x002
1025 (0x401)    PPN=0x003, V=1           L1[1] → points to L2 at PPN=0x003
1026-2047       0x00000000               L1[2-1023] → invalid (unmapped)

2048 (0x800)    PPN=0x100, R=1,W=1,U=1  L2[0] → user data page
2049 (0x801)    PPN=0x101, R=1,X=1,U=1  L2[1] → user code page
2050 (0x802)    PPN=0x102, R=1,W=1,U=0  L2[2] → supervisor data page
2051 (0x803)    0x00000000               L2[3] → invalid page

3072 (0xC00)    PPN=0x200, R=1,W=1,U=1  L2[0] for L1[1] → user data page
```

---

## Fault Scenarios

| Scenario | What Happens | Exception |
|---|---|---|
| L1 PTE has V=0 | L1 page table entry not valid | Page Fault |
| L2 PTE has V=0 | L2 page table entry not valid | Page Fault |
| L2 not a leaf (R=0,X=0) | Invalid PTE configuration | Page Fault |
| Load but R=0 | Read permission missing | Load Page Fault |
| Store but W=0 | Write permission missing | Store Page Fault |
| Fetch but X=0 | Execute permission missing | Instruction Page Fault |
| User mode but U=0 | Not user-accessible | Access Fault |
| Supervisor but U=1 | S-mode accessing user page (without SUM) | Access Fault |

---
*This document is part of the MMU Design using Verilog HDL project.*
