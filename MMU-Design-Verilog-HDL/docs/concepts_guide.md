# Implementation Plan & Folder Structure Guide

This document outlines the detailed implementation plan (objectives, tasks, expected outputs, and common mistakes for each phase) and describes the folder structure layout of the beginner-friendly Memory Management Unit (MMU) project.

---

## 1. Implementation Plan (Phase-by-Phase)

### Phase 1: Tool Setup
*   **Objective**: Install and configure necessary tools for Verilog simulation and synthesis.
*   **Tasks**: Install Icarus Verilog (`iverilog`), `vvp`, GTKWave, and Yosys.
*   **Expected Output**: Command terminal successfully resolves `iverilog --version` and `yosys --version`.
*   **Common Mistakes**: Forgetting to add tool paths to system environment variables on Windows.

### Phase 2: Address Format Planning
*   **Objective**: Determine address bit layouts for virtual and physical spaces.
*   **Tasks**: Map virtual address width (16-bit) to VPN (8-bit) and Offset (8-bit) based on a 256-byte page size.
*   **Expected Output**: Clear address breakdown diagram.
*   **Common Mistakes**: Aligning page boundaries incorrectly, e.g., using a 9-bit offset for 256-byte pages (should be 8 bits).

### Phase 3: Page Table Design
*   **Objective**: Structure the format and bits of each Page Table Entry (PTE).
*   **Tasks**: Define bit ranges for PPN, Read (R) bit, Write (W) bit, and Valid (V) bit.
*   **Expected Output**: 11-bit entry layout: `[PPN[7:0] | R | W | V]`.
*   **Common Mistakes**: Forgetting the Valid bit, making it impossible to distinguish between a page mapped to Frame 0 and an unmapped page.

### Phase 4: Verilog RTL Module Design
*   **Objective**: Create the top-level parameterized Verilog wrapper.
*   **Tasks**: Define port interfaces (vaddr, paddr, enable, faults) and parameters (VA_WIDTH, PA_WIDTH).
*   **Expected Output**: Synthesizable shell module in `rtl/mmu.v`.
*   **Common Mistakes**: Declaring output ports as `wire` when they need to be assigned inside an `always` block (must be `reg`).

### Phase 5: Address Translation Logic
*   **Objective**: Connect the address bits to perform translation.
*   **Tasks**: Implement combinational extraction of VPN/offset and map to physical address by concatenating PPN and offset.
*   **Expected Output**: Gate-level multiplexer logic mapping virtual page index to physical frame index.
*   **Common Mistakes**: Concatenating the VPN instead of the PPN to the offset, resulting in the original virtual address instead of the translated physical address.

### Phase 6: Valid Bit and Page Fault Logic
*   **Objective**: Enforce page mapping presence.
*   **Tasks**: If the selected PTE valid bit is `0`, assert `page_fault = 1` and clear `trans_valid`.
*   **Expected Output**: Correct fault behavior on unmapped pages.
*   **Common Mistakes**: Generating page faults even when `enable` is low (should only fault when active).

### Phase 7: Permission Checking Logic
*   **Objective**: Validate read/write access controls.
*   **Tasks**: Check `wr_access` against `pte_w` and `pte_r` to generate `prot_fault`.
*   **Expected Output**: Protection fault asserts when writing to read-only pages.
*   **Common Mistakes**: Writing `wr_access && pte_w` as the fault trigger (this is the success condition; the fault trigger is `wr_access && !pte_w`).

### Phase 8: Testbench Creation
*   **Objective**: Write stimulus code to verify functionality.
*   **Tasks**: Write clock generators, reset pulses, page table loading tasks, and self-checking assertions.
*   **Expected Output**: Executable self-checking testbench in `tb/tb_mmu.v`.
*   **Common Mistakes**: Attempting to check combinational outputs at the exact same time step as input assignments (must insert a `#1` delay to let logic settle).

### Phase 9: Simulation and Waveform Verification
*   **Objective**: Verify logic correctness visually.
*   **Tasks**: Compile using `iverilog`, run using `vvp`, dump VCD files, and open GTKWave to check transitions.
*   **Expected Output**: 100% passing test logs and clean waveform traces.
*   **Common Mistakes**: Not adding `$dumpfile` or `$dumpvars` to the testbench, resulting in no VCD waveform output.

### Phase 10: Synthesis and Report Analysis
*   **Objective**: Analyze physical hardware resource count.
*   **Tasks**: Run Yosys script to map RTL to generic gates, and review cell counters.
*   **Expected Output**: Netlist and cell usage reports under `reports/`.
*   **Common Mistakes**: Designing unintentional latches (incomplete `if-else` blocks) that Yosys synthesizes into latch cells rather than combinational gates.

### Phase 11: GitHub Upload
*   **Objective**: Clean and present the project repository.
*   **Tasks**: Commit files, set repository parameters, write a rich `README.md`, and format the project portfolio.
*   **Expected Output**: Clean GitHub repository ready for review.
*   **Common Mistakes**: Uploading compiled binaries, simulation output directories, or huge `.vcd` files (these must be ignored in `.gitignore`).

---

## 2. Folder Structure Explanation

The repository is organized according to the structure below:

*   **`rtl/`**: Contains synthesizable Verilog source code files (e.g., [mmu.v](file:///Users/lohithnandyal/Desktop/Memory%20Management%20Unit%20%28MMU%29%20Design%20using%20Verilog%20HDL/MMU-Design-Verilog-HDL/rtl/mmu.v)).
*   **`tb/`**: Contains non-synthesizable self-checking testbench files (e.g., [tb_mmu.v](file:///Users/lohithnandyal/Desktop/Memory%20Management%20Unit%20%28MMU%29%20Design%20using%20Verilog%20HDL/MMU-Design-Verilog-HDL/tb/tb_mmu.v)).
*   **`constraints/`**: Holds the FPGA board mapping files (`.xdc` / `.sdc` files) that bind Verilog ports to physical pins.
*   **`simulation/`**: Temporary folder that holds compiled simulation executables.
*   **`waveforms/`**: Holds output `.vcd` waveform dumps generated by simulation runs.
*   **`reports/`**: Contains Yosys synthesis logic summaries, cell logs, and schematics.
*   **`images/`**: Holds visual media assets, circuit diagrams, and simulation screenshots.
*   **`docs/`**: Stores markdown documentation guides explaining the project architecture and design concepts.
