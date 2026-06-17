# =============================================================================
# Makefile — MMU Design using Verilog HDL (Spec v2)
# Tools: Icarus Verilog (iverilog/vvp), GTKWave, Yosys
# =============================================================================

SRC  = src/tlb.v src/perm.v src/ptw.v src/mmu.v
TB   = tb/mem_bram.v tb/mmu_tb.v
SIM  = sim/mmu_tb
WAVE = sim/mmu_tb.vcd

.PHONY: all sim wave synth clean help

# Default: compile and run simulation
all: sim

# ---- Compile ----------------------------------------------------------------
$(SIM): $(SRC) $(TB)
	@mkdir -p sim
	iverilog -g2001 -Wall -o $(SIM) $(TB) $(SRC)
	@echo "Compilation successful -> $(SIM)"

# ---- Simulate ---------------------------------------------------------------
sim: $(SIM)
	@echo "Running simulation..."
	vvp $(SIM)

# ---- Waveform ---------------------------------------------------------------
wave: $(WAVE)
	gtkwave $(WAVE) &

# ---- Synthesis (Yosys) ------------------------------------------------------
synth:
	@mkdir -p reports
	yosys -p " \
		read_verilog $(SRC); \
		hierarchy -check -top mmu; \
		proc; opt; fsm; opt; memory; opt; \
		techmap; opt; \
		stat; \
		write_verilog reports/mmu_synth.v; \
		write_json   reports/mmu_synth.json" \
		2>&1 | tee reports/synth.log
	@echo "Synthesis complete. Reports in reports/"

# ---- Clean ------------------------------------------------------------------
clean:
	rm -rf sim/ reports/
	@echo "Clean done."

# ---- Help -------------------------------------------------------------------
help:
	@echo ""
	@echo "  make          — compile + simulate (default)"
	@echo "  make sim      — compile + simulate"
	@echo "  make wave     — open GTKWave (requires prior 'make sim')"
	@echo "  make synth    — synthesize with Yosys"
	@echo "  make clean    — remove generated files"
	@echo ""
	@echo "Manual commands:"
	@echo "  iverilog -g2001 -Wall -o sim/mmu_tb tb/mem_bram.v tb/mmu_tb.v $(SRC)"
	@echo "  vvp sim/mmu_tb"
	@echo "  gtkwave sim/mmu_tb.vcd"
	@echo "  yosys -p 'read_verilog $(SRC); synth -top mmu; stat'"
	@echo ""
