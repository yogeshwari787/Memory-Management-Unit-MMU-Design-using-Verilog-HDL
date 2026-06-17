#!/bin/bash
# =============================================================================
# Script      : simulate.sh
# Project     : Beginner-Friendly Memory Management Unit (MMU) Design
# Description : Compiles and runs the MMU simulation using Icarus Verilog.
# =============================================================================

set -e

# Term colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Script directory lookup, go up one level to project root
PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "${PROJECT_ROOT}"

# Folder creation
mkdir -p waveforms
mkdir -p simulation

echo -e "${CYAN}================================================================${NC}"
echo -e "${CYAN}  Beginner-Friendly MMU — Simulation Runner${NC}"
echo -e "${CYAN}================================================================${NC}"
echo ""

# Compile
echo -e "${BLUE}▶ Compiling RTL and Testbench using Icarus Verilog...${NC}"
iverilog -g2012 -o simulation/mmu_sim \
    -I rtl \
    rtl/mmu.v \
    tb/tb_mmu.v

if [ $? -eq 0 ]; then
    echo -e "${GREEN}  ✓ Compilation Successful${NC}"
else
    echo -e "${RED}  ✗ Compilation FAILED${NC}"
    exit 1
fi

# Run Simulation
echo -e "${BLUE}▶ Running Simulation...${NC}"
vvp simulation/mmu_sim

if [ $? -eq 0 ]; then
    echo -e "${GREEN}  ✓ Simulation Completed${NC}"
else
    echo -e "${RED}  ✗ Simulation FAILED${NC}"
    exit 1
fi

echo ""
echo -e "${CYAN}Waveform file created: waveforms/mmu_test.vcd${NC}"
echo -e "${YELLOW}To view the waveform, open in GTKWave:${NC}"
echo -e "  gtkwave waveforms/mmu_test.vcd"
echo -e "${CYAN}================================================================${NC}"
echo ""
