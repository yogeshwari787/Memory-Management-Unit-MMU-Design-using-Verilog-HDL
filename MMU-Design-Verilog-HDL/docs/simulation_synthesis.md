# Simulation & Synthesis Guide

This guide explains how to compile, simulate, and synthesize the beginner-friendly MMU design across various tools including ModelSim, Vivado, EDA Playground, and Yosys.

---

## 1. Simulation Flows

### Option A: Local Command Line (Icarus Verilog + GTKWave)
This is the easiest path for macOS and Linux users.

1.  **Execute the Simulator Script**:
    ```bash
    chmod +x scripts/simulate.sh
    ./scripts/simulate.sh
    ```
2.  **View Waveform**:
    ```bash
    gtkwave waveforms/mmu_test.vcd
    ```

---

### Option B: EDA Playground (No Software Installed)
EDA Playground allows you to run simulations online inside your browser.

1.  Open [edaplayground.com](https://www.edaplayground.com).
2.  In the **Languages & Libraries** pane:
    *   Set **Testbench + Design** to `SystemVerilog/Verilog`.
    *   Set **Simulator** to `Icarus Verilog 0.10.0` or `Aldec Riviera-PRO`.
    *   Check **Open EPWave after run** to view waveforms.
3.  Copy the code from [mmu.v](file:///Users/lohithnandyal/Desktop/Memory%20Management%20Unit%20%28MMU%29%20Design%20using%20Verilog%20HDL/MMU-Design-Verilog-HDL/rtl/mmu.v) into the **design.sv** tab.
4.  Copy the code from [tb_mmu.v](file:///Users/lohithnandyal/Desktop/Memory%20Management%20Unit%20%28MMU%29%20Design%20using%20Verilog%20HDL/MMU-Design-Verilog-HDL/tb/tb_mmu.v) into the **testbench.sv** tab.
5.  Click **Run** (the Play icon in the left toolbar). Waveforms will display automatically in a pop-up tab.

---

### Option C: ModelSim / QuestaSim Flow
1.  Open ModelSim and create a new project: `File -> New -> Project`. Name it `mmu_project`.
2.  Add files: Add `rtl/mmu.v` and `tb/tb_mmu.v` to the project.
3.  Compile: Right-click files and choose `Compile -> Compile All`.
4.  Start Simulation:
    *   Go to the `Library` tab, expand `work`.
    *   Right-click `tb_mmu` and select `Simulate`.
5.  Add Waves: In the Objects window, select `tb_mmu`, right-click and select `Add Wave`.
6.  Run: Type `run -all` in the ModelSim command console.

---

### Option D: Xilinx Vivado Simulation Flow
1.  Launch Vivado and click **Create Project**.
2.  Add design sources: Add `rtl/mmu.v`.
3.  Add simulation sources: Add `tb/tb_mmu.v`.
4.  Select target board (e.g., Basys 3 or Nexys A7).
5.  In the Flow Navigator, click **Run Simulation -> Run Behavioral Simulation**.
6.  Vivado will compile the sources and open the simulator GUI with waveforms loaded.

---

## 2. Inspecting Waveforms (What to Look For)

When reviewing the waveforms in GTKWave or EPWave, verify the following key states:

1.  **Valid Read Hit (T1 / 45ns - 55ns)**:
    *   `vaddr` = `16'hAB12`, `wr_access` = `0`, `enable` = `1`.
    *   Observe `paddr` resolves instantly to `16'hCD12`.
    *   `trans_valid` rises to `1`, while `page_fault` and `prot_fault` stay `0`.
2.  **Protection Fault on Write (T4 / 75ns - 85ns)**:
    *   `vaddr` = `16'h3378`, `wr_access` = `1` (Write).
    *   Observe `prot_fault` rises to `1` because page `0x33` is read-only.
    *   `paddr` is zeroed out and `trans_valid` drops to `0`.
3.  **Page Fault on Unmapped Page (T6 / 95ns - 105ns)**:
    *   `vaddr` = `16'hEE00`.
    *   Observe `page_fault` rises to `1` because page `0xEE` has its valid bit set to `0`.
    *   `trans_valid` drops to `0`.

---

## 3. Synthesis & Resource Report Analysis

To run local synthesis and generate reports:
```bash
# Run Yosys
yosys -s scripts/synth.ys
```

### Resource Utilization Summary
Looking at the Yosys stats generated in `reports/synthesis_log.txt`:
*   **Flip-flops (`$_SDFFCE_PN0P_`)**: `2,816` cells. These are the register bits holding the page table contents.
*   **Logical Muxes (`$_MUX_`)**: `1,274` cells. These form the combinational multiplexer tree that selects the correct 11-bit entry based on the 8-bit VPN.
*   **Logic Gates (AND/NAND/OR/NOR/NOT)**: Over `5,000` combined cells. These are the standard gates used to verify access permissions, route inputs, and calculate faults.
*   **Clean design**: No latch warnings or multi-driven nets are found by the check pass (`Found and reported 0 problems`).
