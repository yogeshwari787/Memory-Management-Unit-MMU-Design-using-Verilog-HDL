# FPGA Implementation Guide

## Overview

This document provides complete instructions for implementing the MMU design on FPGA hardware, as well as the full **virtual simulation** flow for students without FPGA boards.

---

## Option 1: Virtual Simulation (No Hardware Required)

### Tools Required

| Tool | Purpose | Installation (macOS) | Installation (Ubuntu) |
|---|---|---|---|
| Icarus Verilog | Compile & simulate | `brew install icarus-verilog` | `sudo apt install iverilog` |
| GTKWave | View VCD waveforms | `brew install gtkwave` | `sudo apt install gtkwave` |
| Yosys | Logic synthesis | `brew install yosys` | `sudo apt install yosys` |

### Step-by-Step Installation (macOS)

```bash
# Step 1: Install Homebrew (if not installed)
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

# Step 2: Install Icarus Verilog
brew install icarus-verilog

# Step 3: Install GTKWave
brew install gtkwave

# Step 4: Install Yosys
brew install yosys

# Step 5: Verify installations
iverilog -V      # Should show version info
gtkwave --version  # Should show version
yosys --version   # Should show version
```

### Step-by-Step Installation (Ubuntu/Debian)

```bash
# Step 1: Update package list
sudo apt update

# Step 2: Install all tools
sudo apt install -y iverilog gtkwave yosys

# Step 3: Verify
iverilog -V
gtkwave --version
yosys --version
```

### Step-by-Step Installation (Windows)

```
1. Download Icarus Verilog from: http://bleyer.org/icarus/
   - Run the installer, check "Add to PATH"

2. Download GTKWave from: http://gtkwave.sourceforge.net/
   - Extract and add bin/ to PATH

3. Download Yosys from: http://www.clifford.at/yosys/download.html
   - Or use Windows Subsystem for Linux (WSL)

4. Alternative: Use EDA Playground (https://edaplayground.com)
   - Free, browser-based, no installation needed
```

### Running Simulation

```bash
# Navigate to project directory
cd MMU-Verilog

# Make scripts executable
chmod +x scripts/simulate.sh
chmod +x scripts/run_all.sh

# Run all testbenches
./scripts/simulate.sh

# Or run individual testbenches
./scripts/simulate.sh tlb    # TLB only
./scripts/simulate.sh ptw    # PTW only
./scripts/simulate.sh mmu    # MMU top only

# View waveforms
gtkwave waveforms/mmu_top_test.vcd &
gtkwave waveforms/tlb_test.vcd &
gtkwave waveforms/ptw_test.vcd &

# Run Yosys synthesis
yosys -s scripts/synth.ys

# Run everything (simulation + synthesis)
./scripts/run_all.sh
```

### Using EDA Playground (Online, No Install)

1. Go to [https://edaplayground.com](https://edaplayground.com)
2. Create free account
3. Select **Icarus Verilog** as simulator
4. Paste RTL files in the left panel
5. Paste testbench in the right panel
6. Check **"Open EPWave after run"** for waveforms
7. Click **Run**

---

## Option 2: FPGA Implementation (Hardware Required)

### Supported FPGA Boards

| Board | FPGA | Price | Recommended |
|---|---|---|---|
| Basys 3 | Xilinx Artix-7 (XC7A35T) | ~$150 | ✓ Good for students |
| Nexys A7 | Xilinx Artix-7 (XC7A100T) | ~$265 | ✓ More resources |
| Arty A7 | Xilinx Artix-7 (XC7A35T) | ~$130 | ✓ Budget option |
| DE10-Lite | Intel MAX 10 | ~$85 | For Quartus users |
| DE1-SoC | Intel Cyclone V | ~$250 | For Quartus users |

### Xilinx Vivado Setup

```bash
# Step 1: Download Vivado
# Go to: https://www.xilinx.com/support/download.html
# Download: Vivado ML Edition (free WebPACK license)
# Size: ~30 GB (full) or ~8 GB (WebPACK only)

# Step 2: Install
# Linux:
chmod +x Xilinx_Unified_*_Lin64.bin
./Xilinx_Unified_*_Lin64.bin
# Select "Vivado" → "WebPACK" (free, no license needed)
# Install to /opt/Xilinx/Vivado/2023.2/

# Step 3: Set up environment
source /opt/Xilinx/Vivado/2023.2/settings64.sh
# Or add to ~/.bashrc

# Step 4: Launch Vivado
vivado &
```

### Vivado Project Creation (GUI)

```
1. Open Vivado → Create Project → Next
2. Project Name: "MMU_Verilog" → Next
3. Project Type: RTL Project → Next
4. Add Sources:
   - rtl/mmu_top.v
   - rtl/tlb.v
   - rtl/page_table_walker.v
   - rtl/permission_checker.v
   - rtl/lru_controller.v
5. Add Constraints:
   - constraints/mmu_constraints.xdc
6. Select Part:
   - Basys 3:  xc7a35tcpg236-1
   - Nexys A7: xc7a100tcsg324-1
7. Finish
```

### Vivado Project Creation (TCL Script)

```tcl
# Save as scripts/vivado_create.tcl
# Run: vivado -mode batch -source scripts/vivado_create.tcl

create_project mmu_vivado ./vivado_project -part xc7a100tcsg324-1

# Add RTL sources
add_files {
    rtl/mmu_top.v
    rtl/tlb.v
    rtl/page_table_walker.v
    rtl/permission_checker.v
    rtl/lru_controller.v
}

# Add constraints
add_files -fileset constrs_1 constraints/mmu_constraints.xdc

# Set top module
set_property top mmu_top [current_fileset]

# Run synthesis
launch_runs synth_1 -jobs 4
wait_on_run synth_1

# Run implementation
launch_runs impl_1 -jobs 4
wait_on_run impl_1

# Generate bitstream
launch_runs impl_1 -to_step write_bitstream -jobs 4
wait_on_run impl_1

puts "Vivado build complete!"
```

### FPGA Build Steps

```
Step 1: Run Synthesis
  - Click "Run Synthesis" in Vivado
  - Wait for completion (~2-5 minutes)
  - Review: Utilization Report, Timing Report

Step 2: Run Implementation
  - Click "Run Implementation"
  - Wait for completion (~3-10 minutes)
  - Review: Place & Route, Timing Closure

Step 3: Generate Bitstream
  - Click "Generate Bitstream"
  - Wait for completion (~2-5 minutes)
  - Output: .bit file for programming

Step 4: Program FPGA
  - Connect FPGA board via USB
  - Open Hardware Manager
  - Auto Connect → Program Device
  - Select .bit file → Program

Step 5: Test on Hardware
  - Use switches for cpu_req, access_type, priv_mode
  - LEDs show: mmu_valid, mmu_busy, page_fault, access_fault
  - Use ILA (Integrated Logic Analyzer) for internal signals
```

### Expected Synthesis Results

| Resource | Estimated Usage | Artix-7 Available |
|---|---|---|
| LUTs | ~2,000-3,000 | 63,400 (A100T) |
| Flip-Flops | ~1,500-2,000 | 126,800 |
| BRAM (36 Kb) | 2-4 blocks | 135 |
| DSP Slices | 0 | 240 |
| Clock Frequency | ~100-150 MHz | — |

---

## Yosys Synthesis Report Interpretation

When you run `yosys -s scripts/synth.ys`, the output includes:

### Key Sections to Understand

```
=== mmu_top ===

   Number of wires:                xxx
   Number of wire bits:            xxxx
   Number of public wires:         xxx
   Number of public wire bits:     xxxx
   Number of memories:             x
   Number of memory bits:          xxxxx
   Number of processes:            0
   Number of cells:                xxxx
     $_AND_                        xxx     ← AND gates
     $_DFFE_PP_                    xxx     ← D flip-flops with enable
     $_DFF_P_                      xxx     ← D flip-flops
     $_MUX_                        xxx     ← Multiplexers
     $_NOT_                        xxx     ← Inverters
     $_OR_                         xxx     ← OR gates
     $_XOR_                        xxx     ← XOR gates
```

### What to Report

1. **Total Cell Count**: Overall design complexity
2. **Flip-Flop Count**: Sequential logic (registers, state)
3. **Memory Bits**: TLB storage + BRAM
4. **Combinational Cells**: AND, OR, MUX (affects critical path)

---

## Simulation vs FPGA Comparison

| Aspect | Simulation (Icarus Verilog) | FPGA (Vivado) |
|---|---|---|
| Hardware Needed | ✗ None | ✓ FPGA Board |
| Cost | Free | $85-$265 (board) |
| Speed | Slow (software) | Real-time (hardware) |
| Debugging | VCD waveforms | ILA + VCD |
| Synthesis | Yosys (generic) | Vivado (Xilinx-specific) |
| Timing | Not real | Real clock constraints |
| Verification | Testbench only | Testbench + hardware test |
| GitHub Value | High | Very High |

---
*This document is part of the MMU Design using Verilog HDL project.*
