#!/bin/bash
# =============================================================================
# Script  : run_all.sh
# Project : Memory Management Unit (MMU) Design using Verilog HDL
# Description:
#   Master script that runs both simulation and synthesis in sequence.
#   1. Compiles and simulates all testbenches (iverilog + vvp)
#   2. Runs Yosys synthesis for gate-level analysis
#   3. Reports overall project status
#
# Usage:
#   chmod +x scripts/run_all.sh
#   ./scripts/run_all.sh
#
# Prerequisites:
#   - Icarus Verilog: brew install icarus-verilog
#   - Yosys:          brew install yosys
#   - GTKWave:        brew install gtkwave (optional, for viewing)
# =============================================================================

set -e

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
MAGENTA='\033[0;35m'
NC='\033[0m'

PROJECT_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

echo -e "${MAGENTA}╔══════════════════════════════════════════════════════════════╗${NC}"
echo -e "${MAGENTA}║                                                              ║${NC}"
echo -e "${MAGENTA}║    Memory Management Unit (MMU) — Full Project Build         ║${NC}"
echo -e "${MAGENTA}║    Verilog HDL | Sv32 | TLB + PTW + Permission Checker       ║${NC}"
echo -e "${MAGENTA}║                                                              ║${NC}"
echo -e "${MAGENTA}╚══════════════════════════════════════════════════════════════╝${NC}"
echo ""

# Create output directories
mkdir -p "${PROJECT_ROOT}/waveforms"
mkdir -p "${PROJECT_ROOT}/reports"
mkdir -p "${PROJECT_ROOT}/simulation"

# =========================================================================
# Phase 1: Simulation
# =========================================================================
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${CYAN}  PHASE 1: SIMULATION (Icarus Verilog)${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""

if command -v iverilog &> /dev/null; then
    bash "${PROJECT_ROOT}/scripts/simulate.sh" all
    SIM_STATUS=$?
else
    echo -e "${YELLOW}[SKIP] Icarus Verilog not installed. Skipping simulation.${NC}"
    echo -e "  Install: brew install icarus-verilog"
    SIM_STATUS=1
fi

echo ""

# =========================================================================
# Phase 2: Synthesis
# =========================================================================
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo -e "${CYAN}  PHASE 2: SYNTHESIS (Yosys)${NC}"
echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
echo ""

if command -v yosys &> /dev/null; then
    cd "${PROJECT_ROOT}"
    yosys -s scripts/synth.ys 2>&1 | tee reports/synthesis_log.txt
    SYNTH_STATUS=$?

    if [ ${SYNTH_STATUS} -eq 0 ]; then
        echo -e "${GREEN}  ✓ Synthesis completed successfully${NC}"
    else
        echo -e "${RED}  ✗ Synthesis FAILED${NC}"
    fi
else
    echo -e "${YELLOW}[SKIP] Yosys not installed. Skipping synthesis.${NC}"
    echo -e "  Install: brew install yosys"
    SYNTH_STATUS=1
fi

echo ""

# =========================================================================
# Phase 3: Summary
# =========================================================================
echo -e "${MAGENTA}╔══════════════════════════════════════════════════════════════╗${NC}"
echo -e "${MAGENTA}║                    BUILD SUMMARY                             ║${NC}"
echo -e "${MAGENTA}╠══════════════════════════════════════════════════════════════╣${NC}"

if [ ${SIM_STATUS:-1} -eq 0 ]; then
    echo -e "${MAGENTA}║${NC}  Simulation:  ${GREEN}✓ PASSED${NC}                                      ${MAGENTA}║${NC}"
else
    echo -e "${MAGENTA}║${NC}  Simulation:  ${RED}✗ FAILED / SKIPPED${NC}                              ${MAGENTA}║${NC}"
fi

if [ ${SYNTH_STATUS:-1} -eq 0 ]; then
    echo -e "${MAGENTA}║${NC}  Synthesis:   ${GREEN}✓ PASSED${NC}                                      ${MAGENTA}║${NC}"
else
    echo -e "${MAGENTA}║${NC}  Synthesis:   ${RED}✗ FAILED / SKIPPED${NC}                              ${MAGENTA}║${NC}"
fi

echo -e "${MAGENTA}╠══════════════════════════════════════════════════════════════╣${NC}"
echo -e "${MAGENTA}║${NC}  Waveforms: waveforms/*.vcd                                  ${MAGENTA}║${NC}"
echo -e "${MAGENTA}║${NC}  Netlist:   reports/mmu_synth.v                               ${MAGENTA}║${NC}"
echo -e "${MAGENTA}║${NC}  Synth Log: reports/synthesis_log.txt                         ${MAGENTA}║${NC}"
echo -e "${MAGENTA}╚══════════════════════════════════════════════════════════════╝${NC}"
echo ""
echo -e "${YELLOW}Next Steps:${NC}"
echo -e "  1. View waveforms:  gtkwave waveforms/mmu_top_test.vcd"
echo -e "  2. Open dashboard:  open dashboard.html"
echo -e "  3. Push to GitHub:  git add . && git commit -m 'MMU project complete'"
echo ""
