# Access Permissions & Memory Protection

## Overview

The MMU enforces memory protection through **Page Table Entry (PTE) permission bits**. Every memory access is checked against these bits before the physical address is delivered.

---

## Permission Bits in PTE

| Bit | Name | Meaning |
|---|---|---|
| V (bit 0) | Valid | Page is mapped and PTE is valid |
| R (bit 1) | Read | Page allows load (read) access |
| W (bit 2) | Write | Page allows store (write) access |
| X (bit 3) | Execute | Page allows instruction fetch |
| U (bit 4) | User | Page is accessible from User mode |
| G (bit 5) | Global | Page mapping is global (all ASIDs) |
| A (bit 6) | Accessed | Hardware-set on first access |
| D (bit 7) | Dirty | Hardware-set on first write |

---

## Access Type Checking

### Permission Matrix

| Access Type | Required Bit | Fault if Missing |
|---|---|---|
| Load (Read) | R = 1 | Load Page Fault |
| Store (Write) | W = 1 | Store Page Fault |
| Instruction Fetch | X = 1 | Instruction Page Fault |

### Verilog Implementation

```verilog
// From permission_checker.v
case (access_type)
    LOAD: begin   // 2'b00
        if (pte_r) permission_ok = 1'b1;
        else       page_fault    = 1'b1;
    end
    STORE: begin  // 2'b01
        if (pte_w) permission_ok = 1'b1;
        else       page_fault    = 1'b1;
    end
    FETCH: begin  // 2'b10
        if (pte_x) permission_ok = 1'b1;
        else       page_fault    = 1'b1;
    end
endcase
```

---

## Privilege Mode Checking

### User Mode (priv_mode = 0)
- Can ONLY access pages with U = 1
- If U = 0 → **Access Fault** (user cannot access supervisor pages)

### Supervisor Mode (priv_mode = 1)
- Can ONLY access pages with U = 0 (by default)
- If U = 1 → **Access Fault** (supervisor cannot access user pages without SUM)
- Note: In real RISC-V, the SUM (Supervisor User Memory access) bit in `sstatus` can override this

### Privilege Check Truth Table

| priv_mode | PTE.U | Result |
|---|---|---|
| User (0) | 1 | ✓ Access allowed (user page, user mode) |
| User (0) | 0 | ✗ Access Fault (supervisor page, user mode) |
| Supervisor (1) | 0 | ✓ Access allowed (supervisor page, supervisor mode) |
| Supervisor (1) | 1 | ✗ Access Fault (user page, supervisor mode) |

### Verilog Implementation

```verilog
// From permission_checker.v
if (priv_mode == USER && !pte_u) begin
    // User trying to access Supervisor page
    access_fault  = 1'b1;
end else if (priv_mode == SUPERVISOR && pte_u) begin
    // Supervisor trying to access User page (without SUM)
    access_fault  = 1'b1;
end
```

---

## Complete Permission Check Flow

```
                    ┌───────────────┐
                    │  PTE Fetched  │
                    │  from PTW/TLB │
                    └───────┬───────┘
                            │
                    ┌───────▼───────┐
                    │   V bit = 1?  │
                    └───┬───────┬───┘
                   NO   │       │ YES
                ┌───────▼──┐    │
                │Page Fault│    │
                │(invalid) │    │
                └──────────┘    │
                        ┌───────▼───────┐
                        │  User mode?   │
                        └───┬───────┬───┘
                       YES  │       │ NO (Supervisor)
                    ┌───────▼──┐  ┌─▼────────────┐
                    │  U = 1?  │  │   U = 0?      │
                    └──┬────┬──┘  └──┬────────┬───┘
                  YES  │  NO│   YES  │     NO │
                       │    │        │        │
                       │  ┌─▼─────┐  │  ┌─────▼────┐
                       │  │Access │  │  │ Access    │
                       │  │Fault  │  │  │ Fault     │
                       │  └───────┘  │  └──────────┘
                       │             │
                ┌──────▼─────────────▼──────┐
                │    Check Access Type      │
                ├───────────────────────────┤
                │ LOAD?  → R=1? → OK        │
                │ STORE? → W=1? → OK        │
                │ FETCH? → X=1? → OK        │
                │ Otherwise → Page Fault    │
                └──────────┬────────────────┘
                           │ OK
                   ┌───────▼───────┐
                   │ permission_ok │
                   │    = 1        │
                   └───────────────┘
```

---

## Typical Page Configurations

### User Code Section (.text)
```
PTE: R=1, W=0, X=1, U=1
Allows: User Fetch ✓, User Read ✓
Blocks: User Write ✗ (self-modifying code prevention)
Use case: Compiled program instructions
```

### User Data Section (.data, .bss, heap)
```
PTE: R=1, W=1, X=0, U=1
Allows: User Read ✓, User Write ✓
Blocks: User Fetch ✗ (DEP/NX protection)
Use case: Global variables, heap allocations
```

### User Read-Only Data (.rodata)
```
PTE: R=1, W=0, X=0, U=1
Allows: User Read ✓
Blocks: User Write ✗, User Fetch ✗
Use case: String constants, lookup tables
```

### Kernel Code
```
PTE: R=1, W=0, X=1, U=0
Allows: Supervisor Fetch ✓, Supervisor Read ✓
Blocks: Any User access ✗ (privilege isolation)
Use case: OS kernel instructions
```

### Kernel Data
```
PTE: R=1, W=1, X=0, U=0
Allows: Supervisor Read ✓, Supervisor Write ✓
Blocks: Any User access ✗, Execute ✗
Use case: Kernel data structures, page tables themselves
```

### Shared Memory (via Global bit)
```
PTE: R=1, W=1, X=0, U=1, G=1
Allows: Any ASID can access
Use case: Shared libraries, inter-process communication
```

---

## ASID (Address Space ID) Protection

### What is ASID?
- Each process gets a unique ASID (9 bits → 512 possible ASIDs)
- TLB entries are tagged with ASID
- On context switch: OS changes ASID in `satp` CSR
- TLB entries from other processes **do not match** → no stale translations

### ASID vs SFENCE.VMA
```
Without ASID:
  Context switch → SFENCE.VMA (flush ALL TLB) → expensive!

With ASID:
  Context switch → Change satp.ASID → TLB entries auto-filtered
  Only SFENCE.VMA when recycling ASIDs or modifying page tables
```

### Global Pages (G=1)
- Global pages are **NOT filtered by ASID**
- Hit regardless of current ASID
- Used for: kernel mappings, shared libraries
- Not flushed by `SFENCE.VMA` with ASID-specific flush

---

## Security Implications

| Attack | MMU Protection |
|---|---|
| Buffer overflow → code execution | W+X mutual exclusion (DEP/NX) |
| Privilege escalation | U/S mode separation |
| Process memory snooping | ASID isolation in TLB |
| DMA-based attacks | IOMMU (separate MMU for devices) |
| Return-oriented programming (ROP) | ASLR via random VA mapping |
| Kernel address leak | KASLR + supervisor-only pages |

---
*This document is part of the MMU Design using Verilog HDL project.*
