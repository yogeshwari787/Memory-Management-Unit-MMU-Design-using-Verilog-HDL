# Memory Management Unit (MMU) Design using Verilog HDL — Spec v2

> **Industry context:** MMUs are central to OS isolation, virtualisation, and
> security in every modern CPU/SoC. This project covers front-end RTL,
> cache/TLB micro-architecture, permission enforcement, low-power clock
> gating, and functional verification — skills used in CPU/IP teams across
> mobile, server, and embedded domains.

---

## Project Overview

| Parameter | Value |
|---|---|
| Virtual Address Width (VAW) | 32 bits |
| Physical Address Width (PAW) | 32 bits |
| Page Size | 4 KB |
| VPN | VA[31:12] (20 bits) |
| Offset | VA[11:0] (12 bits) |
| PPN | PA[31:12] (20 bits) |
| ASID Width | 8 bits |
| TLB Organisation | 4-way set-associative, 16 sets, 64 entries |
| TLB Replacement | Pseudo-LRU (PLRU, 3-bit binary tree per set) |
| Page Table | One-level; `addr = satp_base + VPN × 4` |
| PTW States | `IDLE → READ → OUT` |
| Low Power | Clock-enable gating on TLB and PTW; hold outputs when idle |

### PTE Layout (spec-defined)

```
Bit [31:12]  PPN  — Physical Page Number (20 bits)
Bit [11]     V    — Valid
Bit [10]     R    — Read permission
Bit  [9]     W    — Write permission
Bit  [8]     X    — Execute permission
Bit  [7]     U    — User-accessible
Bits [6:0]   —    Reserved
```

### CSRs (inside `mmu.v`)

| CSR | Width | Description |
|---|---|---|
| `csr_satp_base` | 32 | Page-table base (byte address) |
| `csr_satp_asid` | 8 | Current Address Space Identifier |
| `csr_enable` | 1 | 1 = translation on, 0 = bypass (PA = VA) |

---

## File Structure

```
MMU-Spec-v2/
├── src/
│   ├── tlb.v          4-way SA TLB with PLRU, clock-enable
│   ├── perm.v         Combinational permission checker
│   ├── ptw.v          One-level page table walker (IDLE/READ/OUT)
│   └── mmu.v          Top-level integration + CSR control + FSM
├── tb/
│   ├── mem_bram.v     Synchronous BRAM page-table model (1-cycle latency)
│   └── mmu_tb.v       Self-checking testbench (8 scenarios)
├── sim/               Generated: VCD waveform, simulation binary
├── reports/           Generated: synthesis netlist + stats
├── Makefile
└── README.md
```

---

## Build & Run

### Prerequisites

```bash
brew install icarus-verilog gtkwave yosys   # macOS
# or
sudo apt install iverilog gtkwave yosys     # Ubuntu/Debian
```

### Simulate (Icarus Verilog)

```bash
cd MMU-Spec-v2

# Compile + simulate (single command)
make

# Or step-by-step:
iverilog -g2001 -Wall -o sim/mmu_tb \
    tb/mem_bram.v tb/mmu_tb.v \
    src/tlb.v src/perm.v src/ptw.v src/mmu.v

vvp sim/mmu_tb
```

### View Waveforms (GTKWave)

```bash
make wave
# or
gtkwave sim/mmu_tb.vcd
```

### Synthesise (Yosys)

```bash
make synth
# or
yosys -p "
  read_verilog src/tlb.v src/perm.v src/ptw.v src/mmu.v;
  hierarchy -check -top mmu;
  proc; opt; fsm; opt; memory; opt;
  techmap; opt;
  stat;
  write_verilog reports/mmu_synth.v"
```

---

## Test Coverage

| # | Scenario | Key Check |
|---|---|---|
| 1 | **TLB miss → PTW refill** | PTW walks BRAM, refills TLB; `PA=0x00100ABC` |
| 2 | **TLB hit** | Same VA hits TLB without PTW; `PA=0x00100ABC` |
| 3 | **Permission fault** | LOAD on R=0 page → `page_fault` |
| 4 | **Execute fault** | IFETCH on X=0 page → `execute_fault` |
| 5 | **ASID isolation** | ASID switch → TLB miss → PTW re-walk; correct PA |
| 6 | **Bypass mode** | `csr_enable=0` → `PA = VA` |
| 7 | **PTW bus error** | Out-of-range VPN → BRAM `bus_err` → `bus_fault` |
| 8 | **PLRU eviction** | Fill all 4 ways; 5th access evicts LRU (way 0, VPN=0) |

---

## Architecture

### Translation Flow

```
CPU req  →  [BYPASS]  →  PA = VA  (when csr_enable=0)
              ↓ (csr_enable=1)
         [TLB LOOKUP] — hit ──────────────────┐
              ↓ miss                           ↓
         [PTW FSM]  →  BRAM read (1 cycle)   [PERM CHECK]
              ↓ done                           ↓
         [TLB REFILL]                    allow → PA output
              └───────────────────────→  fault → page/exec/bus fault
```

### PLRU Binary Tree (per set, 3 bits)

```
          plru[2]
         /       \
      plru[1]  plru[0]
      /  \      /  \
    W0   W1   W2   W3

Victim: plru[2]=0 → left  → plru[1]=0→W0, plru[1]=1→W1
        plru[2]=1 → right → plru[0]=0→W2, plru[0]=1→W3

Update on access to way W:
  W0: {1,1,cur[0]}    W1: {1,0,cur[0]}
  W2: {0,cur[1],1}    W3: {0,cur[1],0}
```

### Clock Enable Strategy (Low Power)

```
State       clk_en_tlb   clk_en_ptw   Effect
─────────────────────────────────────────────────────────
IDLE             0            0        Both gated — idle power
TLB_WAIT         1            0        TLB active; PTW off
TLB_CHECK        0            0        TLB holds output
PTW              0            1        PTW active; TLB off
PERM             1*           0        TLB refill commit (*from PTW done)
```

---

## Verification Notes

- **Self-checking testbench:** All 8 test scenarios have explicit `[PASS]` /
  `[FAIL]` checks via a `check()` task.
- **NBA timing discipline:** Stimulus is driven on `negedge clk` with
  blocking assignments. Results are sampled via `wait()` which fires *after*
  the non-blocking assignment (NBA) region settles — the same pattern used
  in the verified MMU-Verilog project.
- **PLRU determinism:** `flush_all` resets both valid bits *and* PLRU state
  to `000`, making the fill order in Test 8 deterministic and independently
  verifiable.
- **Bus error:** BRAM asserts `bus_err` for word addresses ≥ 1024 (4 KB).
  The PTW propagates this as `bus_fault` on the MMU output.
- **Alignment fault / Bus fault:** Bus fault is implemented. Alignment fault
  is marked optional in the spec and not implemented (requires VA alignment
  check at the CPU boundary, outside the MMU).

---

## PPA Discussion

| Metric | Analysis |
|---|---|
| **Performance** | TLB hit: ~3 cycles. TLB miss + PTW: ~8 cycles (IDLE→TLB_WAIT→TLB_CHECK→PTW×3→PERM). Hit rate dominates real workload latency. |
| **Power** | Clock-enable gating prevents unnecessary register updates in TLB and PTW when idle. Registers hold their last value (no glitch power). |
| **Area** | TLB: 64 entries × (20+8+1+20+4) bits ≈ 3.4 Kbit tag+data. PLRU: 16×3=48 bits. PTW FSM: 2-bit state + control regs. Total RTL is synthesisable to < 5K gates. |
| **Frequency** | Combinational paths: PLRU victim select (mux tree), permission checker (priority encoder). Both are < 5 logic levels; easily meets 500 MHz in 28 nm. |

---

## Future Extensions

| Extension | Description |
|---|---|
| Two-level paging | Add L1 (VPN[19:10]) and L2 (VPN[9:0]) walk states to PTW FSM |
| Superpages | Detect leaf PTE at L1 (4 MB pages); mask offset bits accordingly |
| Parallel PTW | Dual-issue PTW with independent memory channels; merge arbitration |
| AXI4 PTW | Replace BRAM interface with AXI4 read channel for real SoC integration |
| TLB shootdown | Add `sfence_vpn` / `sfence_asid` qualified flush for multi-core |
| `sfence.vma` full | Extend `flush_all` with per-ASID and per-VA selective invalidation |
