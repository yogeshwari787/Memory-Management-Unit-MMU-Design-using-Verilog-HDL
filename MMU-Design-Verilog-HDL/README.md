# 🧠 Memory Management Unit (MMU) Design using Verilog HDL

Welcome to the **Beginner-Friendly Memory Management Unit (MMU)** design repository. This project is specifically designed to help VLSI and computer architecture students understand the fundamentals of hardware address translation, paging, and memory protection.

Unlike complex multi-level page table walking architectures, this design implements a **direct-mapped, single-cycle combinational address translation** with register-backed page table storage, making it exceptionally easy to simulate, inspect waveforms, and implement on physical FPGA hardware.

---

## 🚀 Key Features

*   **16-bit Virtual-to-Physical Translation**: Parameterized word sizing with 16-bit Virtual Address (VA) and 16-bit Physical Address (PA).
*   **256-Byte Page Size**: Features 8-bit page offset and 8-bit Virtual Page Number (VPN), allowing $2^8 = 256$ independent page mappings.
*   **Access Protection Engine**: Checks every read and write transaction against Read (R) and Write (W) page flags.
*   **Status Fault Indicators**: Direct hardware flags for **Page Fault** (unmapped page) and **Protection Fault** (permission violation).
*   **Simple Configuration Port**: Dedicated synchronous write port to load custom page translations from a testbench or supervisor CPU.
*   **100% Synthesizable**: Written in clean, industry-standard Verilog HDL and fully verified using Icarus Verilog and Yosys.

---

## 📂 Project Directory Structure

```
MMU-Design-Verilog-HDL/
├── rtl/
│   └── mmu.v             # Synthesizable MMU Module
├── tb/
│   └── tb_mmu.v          # Self-checking testbench
├── constraints/
│   └── mmu_constraints.xdc # FPGA pin mapping for Nexys A7 / Basys 3
├── scripts/
│   ├── simulate.sh       # Icarus Verilog simulation runner script
│   └── synth.ys          # Yosys synthesis script
├── docs/
│   ├── architecture.md    # Circuit diagrams and address layouts
│   ├── address_translation.md # Step-by-step math and lookup details
│   ├── page_table_design.md   # Register layout and write logic
│   ├── access_permissions.md  # Permission tables and fault matrices
│   └── simulation_synthesis.md # Guide to Vivado, ModelSim, and Yosys
├── simulation/           # Compiled simulation binaries (ignored)
├── waveforms/            # Simulation VCD waveforms (ignored)
├── reports/              # Synthesis logs and netlists
├── LICENSE               # MIT License
└── README.md             # This file
```

---

## 📊 Address Translation Specifications

For our 16-bit virtual memory layout:

```
Virtual Address (16-bit):
+-----------------------------------+-----------------------------------+
|       VPN [15:8] (8 bits)         |      Offset [7:0] (8 bits)        |
+-----------------------------------+-----------------------------------+

Physical Address (16-bit):
+-----------------------------------+-----------------------------------+
|       PPN [15:8] (8 bits)         |      Offset [7:0] (8 bits)        |
+-----------------------------------+-----------------------------------+
```

### Page Table Entry (PTE) Format:
Each entry contains `11 bits`:
*   `[10:3]` : Physical Page Number (PPN) — 8 bits
*   `[2]`    : Read Permission (R) — 1 bit
*   `[1]`    : Write Permission (W) — 1 bit
*   `[0]`    : Valid Bit (V) — 1 bit

---

## 🛠️ Quick Start Guide

### Prerequisites
*   **Simulation**: Icarus Verilog (`iverilog`, `vvp`) and GTKWave.
*   **Synthesis**: Yosys.
*   **Online**: [EDA Playground](https://www.edaplayground.com).

### 1. Run Simulation
Launch the automated test script:
```bash
chmod +x scripts/simulate.sh
./scripts/simulate.sh
```

**Successful Output Log**:
```
================================================================
  Beginner-Friendly MMU — Simulation Runner
================================================================
▶ Compiling RTL and Testbench using Icarus Verilog...
  ✓ Compilation Successful
▶ Running Simulation...
VCD info: dumpfile waveforms/mmu_test.vcd opened for output.
=================================================================
  Beginner-Friendly MMU Unit Testbench — Starting
=================================================================
[PASS]            T1: Valid Read Access (VA: ab12, WR: 0) -> PA: cd12, PF: 0, PROTF: 0, VAL: 1
[PASS]           T2: Valid Write Access (VA: ab34, WR: 1) -> PA: cd34, PF: 0, PROTF: 0, VAL: 1
[PASS]     T3: Read from Read-Only Page (VA: 3356, WR: 0) -> PA: 4456, PF: 0, PROTF: 0, VAL: 1
[PASS] e to Read-Only Page (Prot Fault) (VA: 3378, WR: 1) -> PA: 0000, PF: 0, PROTF: 1, VAL: 0
[PASS] from No-Access Page (Prot Fault) (VA: 559a, WR: 0) -> PA: 0000, PF: 0, PROTF: 1, VAL: 0
[PASS]  from Unmapped Page (Page Fault) (VA: ee00, WR: 0) -> PA: 0000, PF: 1, PROTF: 0, VAL: 0
[PASS]     T7: Access with MMU Disabled (VA: ab12, WR: 0) -> PA: 0000, PF: 0, PROTF: 0, VAL: 0
[PASS] T8: Boundary Address (Zero Page) (VA: 0000, WR: 0) -> PA: 1100, PF: 0, PROTF: 0, VAL: 1
[PASS]  T9: Boundary Address (Max Page) (VA: ffff, WR: 1) -> PA: 22ff, PF: 0, PROTF: 0, VAL: 1

=================================================================
  Beginner-Friendly MMU Testbench Complete
  Tests Run    : 9
  Tests Passed : 9
  Tests Failed : 0
  *** ALL TESTS PASSED SUCCESSFULLY ***
=================================================================
```

### 2. View Waveforms
To view the transition states, launch GTKWave:
```bash
gtkwave waveforms/mmu_test.vcd
```

---

## 🎛️ FPGA Pin Mapping (Nexys A7 / Basys 3)

The design is mapped to physical ports on Xilinx Artix-7 boards using the [mmu_constraints.xdc](file:///Users/lohithnandyal/Desktop/Memory%20Management%20Unit%20%28MMU%29%20Design%20using%20Verilog%20HDL/MMU-Design-Verilog-HDL/constraints/mmu_constraints.xdc) file:

*   **Virtual Address (`vaddr[15:0]`)** $\rightarrow$ **16 Slide Switches (SW0 - SW15)**.
*   **Physical Address (`paddr[15:0]`)** $\rightarrow$ **16 LEDs (LED0 - LED15)**.
*   **Enable Signal (`enable`)** $\rightarrow$ **Center Push Button (BTNC)**.
*   **Access Type (`wr_access`)** $\rightarrow$ **Up Push Button (BTNU)**.
*   **Status Fault Indicators**:
    *   **Page Fault (`page_fault`)** $\rightarrow$ **RGB LED16 Red**.
    *   **Protection Fault (`prot_fault`)** $\rightarrow$ **RGB LED17 Red**.
    *   **Translation Valid (`trans_valid`)** $\rightarrow$ **RGB LED16 Green**.

---

## 📈 Synthesis & Cell Count Statistics

Synthesis was performed using **Yosys** to analyze resource utilization.

```bash
yosys -s scripts/synth.ys
```

### Cells Count:
*   **Sequential Registers (DFFs)**: `2,816` cells (for the 256 Page Table entries).
*   **Lookup Multiplexers**: `1,274` cells (routing VPN to the active entry).
*   **Combinational Logic Gates**: Over `5,000` gate primitives.
*   **Status**: `0 compile warnings or latch errors`.
