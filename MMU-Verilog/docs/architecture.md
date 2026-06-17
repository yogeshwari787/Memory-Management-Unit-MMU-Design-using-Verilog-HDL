# MMU Architecture

## Block Diagram

```
                    ┌─────────────────────────────────────────────────────────┐
                    │                     MMU TOP (mmu_top.v)                 │
                    │                                                         │
  CPU Interface     │   ┌──────────────────────────────────────────────────┐  │
  ─────────────────►│   │                    TLB (tlb.v)                   │  │
  cpu_vaddr[31:0]   │   │  ┌─────────┐  ┌─────────┐         ┌─────────┐  │  │
  cpu_access_type   │   │  │  Way 0   │  │  Way 1   │         │  LRU    │  │  │
  cpu_priv_mode     │   │  │ Set 0-15 │  │ Set 0-15 │◄───────►│ Ctrl    │  │  │
  cpu_asid          │   │  │ V|TAG|PPN│  │ V|TAG|PPN│         │(1-bit)  │  │  │
  cpu_req           │   │  │ R|W|X|U|G│  │ R|W|X|U|G│         └─────────┘  │  │
                    │   │  └────┬─────┘  └─────┬────┘                      │  │
                    │   │       │  HIT/MISS     │                          │  │
                    │   └───────┼───────────────┼──────────────────────────┘  │
                    │           │               │                             │
                    │     ┌─────▼───────────────▼─────┐                      │
                    │     │       HIT?                  │                      │
                    │     │   YES → PPN + Perms         │                      │
                    │     │   NO  → Start PTW           │                      │
                    │     └─────┬───────────────┬──────┘                      │
                    │           │               │                             │
                    │     HIT   │         MISS  │                             │
                    │     ┌─────▼─────┐   ┌─────▼──────────────────────────┐  │
                    │     │ Permission│   │  Page Table Walker (PTW)        │  │
                    │     │ Checker   │   │  (page_table_walker.v)          │  │
                    │     │           │   │                                 │  │
                    │     │ V?R?W?X?  │   │  IDLE → L1_FETCH → L1_WAIT    │  │
                    │     │ U/S mode  │   │       → L1_CHECK → L2_FETCH   │  │
                    │     │           │   │       → L2_WAIT  → L2_CHECK   │  │
                    │     │ OK/FAULT  │   │       → DONE / FAULT          │  │
                    │     └─────┬─────┘   │                                 │  │
                    │           │         │  ┌──────────────────────┐      │  │
                    │           │         │  │  BRAM Page Table     │      │  │
                    │           │         │  │  4096 × 32-bit words │      │  │
                    │           │         │  │  Sv32 PTE format     │      │  │
                    │           │         │  └──────────────────────┘      │  │
                    │           │         └─────────────┬───────────────────┘  │
                    │           │                       │                      │
                    │     ┌─────▼───────────────────────▼──────┐              │
                    │     │           OUTPUT MUX                │              │
  MMU Response      │     │  PA = {PPN[19:0], VA[11:0]}        │              │
  ◄─────────────────│     │  mmu_valid / mmu_page_fault /       │              │
  cpu_paddr[31:0]   │     │  mmu_access_fault / mmu_busy       │              │
  mmu_valid         │     └────────────────────────────────────┘              │
  mmu_page_fault    │                                                         │
  mmu_access_fault  │   SFENCE.VMA ──────► TLB Flush (all / ASID / VA)       │
  mmu_busy          │                                                         │
                    └─────────────────────────────────────────────────────────┘
```

## Module Hierarchy

```
mmu_top
├── tlb
│   └── lru_controller
├── page_table_walker (includes internal BRAM)
└── permission_checker
```

## Module Descriptions

### 1. mmu_top.v (Top Level)
- **Purpose**: Integrates all MMU sub-modules and implements the top-level FSM
- **States**: IDLE → TLB_LOOKUP → (HIT → PERM_CHECK → DONE) | (MISS → PTW_WAIT → PTW_REFILL → PERM_CHECK → DONE)
- **Parameters**: NUM_SETS, WAYS, VPN_WIDTH, PPN_WIDTH, ASID_WIDTH, MEM_DEPTH
- **Interface**: CPU-facing request/response + SFENCE.VMA flush

### 2. tlb.v (Translation Lookaside Buffer)
- **Organization**: 2-way set-associative, 16 sets (32 total entries)
- **Tag**: Upper VPN bits + ASID (25-bit combined tag)
- **Data**: PPN[19:0] + permission bits (R, W, X, U, G)
- **Hit detection**: Combinational tag+ASID match with valid bit
- **Flush**: SFENCE.VMA support (flush_all, flush_asid, flush_va)

### 3. page_table_walker.v (PTW)
- **Algorithm**: Sv32 two-level page table walk
- **Memory**: Internal BRAM (4096 × 32-bit) with 1-cycle read latency
- **FSM**: 8-state machine (IDLE → L1_FETCH → L1_WAIT → L1_CHECK → L2_FETCH → L2_WAIT → L2_CHECK → DONE)
- **Fault detection**: Invalid PTE (V=0), non-leaf at L2

### 4. permission_checker.v
- **Type**: Pure combinational logic
- **Checks**: Valid bit, R/W/X based on access type, User/Supervisor privilege
- **Outputs**: permission_ok, page_fault, access_fault

### 5. lru_controller.v
- **Algorithm**: 1-bit LRU per set (2-way only)
- **Update**: On every TLB access (hit or refill)
- **Query**: Returns victim way on TLB miss

## Signal Timing

### TLB Hit Path (2 clock cycles)
```
Cycle 1: CPU request latched → TLB lookup (combinational hit)
Cycle 2: Permission check → PA output on mmu_valid
```

### TLB Miss Path (~10 clock cycles)
```
Cycle 1:  CPU request latched → TLB lookup → MISS
Cycle 2:  PTW starts → L1 address issued to BRAM
Cycle 3:  L1 BRAM read latency (1 cycle)
Cycle 4:  L1 PTE check → L2 address issued
Cycle 5:  L2 BRAM read latency (1 cycle)  
Cycle 6:  L2 PTE check → PPN extracted
Cycle 7:  PTW done → TLB refill
Cycle 8:  Permission check → PA output
```

## Data Widths

| Signal | Width | Description |
|---|---|---|
| Virtual Address | 32 bits | Full VA from CPU |
| VPN (Virtual Page Number) | 20 bits | VA[31:12] |
| VPN[1] (L1 index) | 10 bits | VA[31:22] |
| VPN[0] (L2 index) | 10 bits | VA[21:12] |
| Page Offset | 12 bits | VA[11:0] — passed through unchanged |
| PPN (Physical Page Number) | 20 bits | From PTE[31:12] |
| Physical Address | 32 bits | {PPN[19:0], Offset[11:0]} |
| ASID | 9 bits | Address Space ID from satp CSR |
| PTE | 32 bits | Page Table Entry (Sv32 format) |
| TLB Set Index | 4 bits | Lower bits of VPN → 16 sets |
| TLB Tag | 16 bits | Upper bits of VPN |

---
*This document is part of the MMU Design using Verilog HDL project.*
