# 🧠 Memory Management Unit (MMU) Design Suite using Verilog HDL

Welcome to the **Memory Management Unit (MMU) Design Suite** repository. This project features three distinct implementations of hardware address translation and memory protection units, ranging from a beginner-friendly combinational design to an industry-grade, low-power, set-associative architecture.

---

## 📁 Repository Structure

This repository is organized into three independent project directories:

```
Memory Management Unit (MMU) Design/
├── MMU-Design-Verilog-HDL/  ← 1. Beginner-Friendly MMU
├── MMU-Verilog/             ← 2. Advanced RISC-V Sv32 MMU
└── MMU-Spec-v2/             ← 3. Spec v2 Low-Power MMU
```

---

## 🚀 Overview of Design Variants

### 1. Beginner-Friendly MMU (`MMU-Design-Verilog-HDL`)
*   **Architecture**: Single-cycle, direct-mapped combinational translation with register-backed page table storage.
*   **Parameters**: 16-bit Virtual/Physical Addresses, 256-Byte page size (8-bit VPN, 8-bit offset).
*   **Protection**: Basic Read (R) and Write (W) validation flags.
*   **Ideal for**: Students and VLSI beginners learning basic address translation and simulation concepts.
*   **Status**: 9/9 Tests Passed.

### 2. Advanced RISC-V Sv32 MMU (`MMU-Verilog`)
*   **Architecture**: Full RISC-V Sv32 compatibility featuring a **2-Way Set-Associative TLB** (32 entries, LRU replacement, ASID process isolation) and a **hierarchical 2-level hardware Page Table Walker (PTW)**.
*   **Parameters**: 32-bit Virtual Address, 32-bit Physical Address, 4KB page size.
*   **Features**: User/Supervisor privilege modes, R/W/X execution flags, selective ASID/VA flushes via `SFENCE.VMA` semantics, translation bypass mode.
*   **Presentation**: Includes an **Interactive Glassmorphism Project Dashboard** (`dashboard.html`) showing code modules, block diagrams, and unit test results.
*   **Status**: 68/68 Tests Passed.

### 3. Spec v2 Low-Power MMU (`MMU-Spec-v2`)
*   **Architecture**: **4-Way Set-Associative TLB** (64 entries) with a **3-bit binary tree Pseudo-LRU (PLRU)** eviction scheme and a **1-level hardware Page Table Walker (PTW)**.
*   **Low-Power Design**: Clock-gating enables for both TLB and PTW logic to hold outputs and prevent register switching when idle.
*   **Parameters**: 32-bit Virtual/Physical Addresses, 4KB page size, 8-bit ASID matching.
*   **CSR Control**: Dedicated control registers for `satp_base`, `satp_asid`, and translation enable.
*   **Status**: 27/27 Tests Passed.

---

## 🛠️ Verification & Synthesis Toolchain

All three variants are fully verified using open-source EDA tools:
*   **Simulator**: Icarus Verilog (`iverilog` & `vvp`)
*   **Waveform Viewer**: GTKWave (`.vcd` output files)
*   **Synthesis**: Yosys Open Synthesis Suite (all modules synthesize with 0 warnings/latch errors)

Refer to the individual project directories for detailed compilation, simulation, and synthesis terminal commands.
