#!/bin/bash
# =============================================================================
# Script  : simulate.sh
# Project : Memory Management Unit (MMU) Design using Verilog HDL
# Description:
#   Compiles and simulates all testbenches using Icarus Verilog (iverilog).
#   Generates VCD waveform files in waveforms/ directory for GTKWave viewing.
#
# Usage:
#   chmod +x scripts/simulate.sh
#   ./scripts/simulate.sh          # Run all testbenches
#   ./scripts/simulate.sh tlb      # Run only TLB testbench
#   ./scripts/simulate.sh ptw      # Run only PTW testbench
#   ./scripts/simulate.sh mmu      # Run only MMU top testbench
#
# Prerequisites:
#   - Icarus Verilog: brew install icarus-verilog (macOS)
#                     sudo apt install iverilog (Ubuntu/Debian)
#   - GTKWave:        brew install gtkwave (macOS)
#                     sudo apt install gtkwave (Ubuntu/Debian)
# =============================================================================

set -e

# Colors for terminal output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Project root (script is in scripts/, go up one level)
PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

# Change to project root to avoid issues with spaces in absolute path names
cd "${PROJECT_ROOT}"

RTL_DIR="rtl"
TB_DIR="tb"
WAVE_DIR="waveforms"
SIM_DIR="simulation"

# Create output directories
mkdir -p "${WAVE_DIR}"
mkdir -p "${SIM_DIR}"

echo -e "${CYAN}================================================================${NC}"
echo -e "${CYAN}  MMU Verilog HDL — Simulation Script${NC}"
echo -e "${CYAN}  Using: Icarus Verilog (iverilog) + VVP${NC}"
echo -e "${CYAN}================================================================${NC}"
echo ""

# Check iverilog is installed
if ! command -v iverilog &> /dev/null; then
    echo -e "${RED}[ERROR] Icarus Verilog (iverilog) not found!${NC}"
    echo -e "${YELLOW}Install with:${NC}"
    echo -e "  macOS:  brew install icarus-verilog"
    echo -e "  Ubuntu: sudo apt install iverilog"
    echo -e "  Windows: Download from http://bleyer.org/icarus/"
    exit 1
fi

# -------------------------------------------------------------------------
# Function: compile and run a testbench
# -------------------------------------------------------------------------
run_testbench() {
    local TB_NAME=$1
    local TB_FILE=$2
    local RTL_FILES=$3
    local OUT_FILE="${SIM_DIR}/${TB_NAME}"

    echo -e "${BLUE}─────────────────────────────────────────────────${NC}"
    echo -e "${YELLOW}▶ Compiling: ${TB_NAME}${NC}"
    echo -e "${BLUE}─────────────────────────────────────────────────${NC}"

    # Compile
    iverilog -g2012 -o "${OUT_FILE}" \
        -I "${RTL_DIR}" \
        ${RTL_FILES} \
        "${TB_FILE}"

    if [ $? -eq 0 ]; then
        echo -e "${GREEN}  ✓ Compilation successful${NC}"
    else
        echo -e "${RED}  ✗ Compilation FAILED${NC}"
        return 1
    fi

    # Run simulation
    echo -e "${YELLOW}▶ Running: ${TB_NAME}${NC}"
    cd "${PROJECT_ROOT}" # VCD paths are relative to project root
    vvp "${OUT_FILE}"

    if [ $? -eq 0 ]; then
        echo -e "${GREEN}  ✓ Simulation completed${NC}"
    else
        echo -e "${RED}  ✗ Simulation FAILED${NC}"
        return 1
    fi

    echo ""
}

# -------------------------------------------------------------------------
# RTL file lists
# -------------------------------------------------------------------------
TLB_RTL="${RTL_DIR}/lru_controller.v ${RTL_DIR}/tlb.v"
PTW_RTL="${RTL_DIR}/page_table_walker.v"
MMU_RTL="${RTL_DIR}/lru_controller.v ${RTL_DIR}/tlb.v ${RTL_DIR}/page_table_walker.v ${RTL_DIR}/permission_checker.v ${RTL_DIR}/mmu_top.v"

# -------------------------------------------------------------------------
# Run selected or all testbenches
# -------------------------------------------------------------------------
TARGET=${1:-all}

case "${TARGET}" in
    tlb)
        run_testbench "tb_tlb" "${TB_DIR}/tb_tlb.v" "${TLB_RTL}"
        ;;
    ptw)
        run_testbench "tb_ptw" "${TB_DIR}/tb_ptw.v" "${PTW_RTL}"
        ;;
    mmu)
        run_testbench "tb_mmu_top" "${TB_DIR}/tb_mmu_top.v" "${MMU_RTL}"
        ;;
    all)
        echo -e "${CYAN}Running ALL testbenches...${NC}"
        echo ""
        run_testbench "tb_tlb"     "${TB_DIR}/tb_tlb.v"     "${TLB_RTL}"
        run_testbench "tb_ptw"     "${TB_DIR}/tb_ptw.v"     "${PTW_RTL}"
        run_testbench "tb_mmu_top" "${TB_DIR}/tb_mmu_top.v" "${MMU_RTL}"
        ;;
    *)
        echo -e "${RED}Unknown target: ${TARGET}${NC}"
        echo "Usage: $0 [tlb|ptw|mmu|all]"
        exit 1
        ;;
esac

# -------------------------------------------------------------------------
# Summary
# -------------------------------------------------------------------------
echo -e "${CYAN}================================================================${NC}"
echo -e "${CYAN}  Simulation Complete!${NC}"
echo -e "${CYAN}================================================================${NC}"
echo ""
echo -e "${GREEN}VCD Waveform files generated in: ${WAVE_DIR}/${NC}"
ls -la "${WAVE_DIR}"/*.vcd 2>/dev/null || echo "  (No VCD files generated)"
echo ""
echo -e "${YELLOW}To view waveforms:${NC}"
echo -e "  gtkwave ${WAVE_DIR}/mmu_top_test.vcd"
echo -e "  gtkwave ${WAVE_DIR}/tlb_test.vcd"
echo -e "  gtkwave ${WAVE_DIR}/ptw_test.vcd"
echo ""
