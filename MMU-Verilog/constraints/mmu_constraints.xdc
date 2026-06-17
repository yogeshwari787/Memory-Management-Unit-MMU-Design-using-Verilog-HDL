## =============================================================================
## Constraints : mmu_constraints.xdc
## Project     : Memory Management Unit (MMU) Design using Verilog HDL
## Target FPGA : Xilinx Artix-7 (Basys 3 / Nexys A7)
## Description :
##   Xilinx Design Constraints file for FPGA implementation.
##   Defines clock, I/O pin assignments, and timing constraints.
##   Modify pin assignments according to your specific FPGA board.
## =============================================================================

## =========================================================================
## Clock Constraint
## Basys 3: 100 MHz onboard clock on pin W5
## Nexys A7: 100 MHz on pin E3
## =========================================================================
## Basys 3 Clock
# create_clock -period 10.000 -name sys_clk -waveform {0 5} [get_ports clk]
# set_property PACKAGE_PIN W5 [get_ports clk]
# set_property IOSTANDARD LVCMOS33 [get_ports clk]

## Nexys A7 Clock
create_clock -period 10.000 -name sys_clk -waveform {0 5} [get_ports clk]
set_property PACKAGE_PIN E3 [get_ports clk]
set_property IOSTANDARD LVCMOS33 [get_ports clk]

## =========================================================================
## Reset (Active Low) — Button
## Nexys A7: CPU_RESETN (active low) = pin C12
## Basys 3: Use BTNU = pin T18
## =========================================================================
set_property PACKAGE_PIN C12 [get_ports rst_n]
set_property IOSTANDARD LVCMOS33 [get_ports rst_n]

## =========================================================================
## LED Outputs (for debug status)
## =========================================================================
## LED[0] = mmu_valid
set_property PACKAGE_PIN H17 [get_ports mmu_valid]
set_property IOSTANDARD LVCMOS33 [get_ports mmu_valid]

## LED[1] = mmu_busy
set_property PACKAGE_PIN K15 [get_ports mmu_busy]
set_property IOSTANDARD LVCMOS33 [get_ports mmu_busy]

## LED[2] = mmu_page_fault
set_property PACKAGE_PIN J13 [get_ports mmu_page_fault]
set_property IOSTANDARD LVCMOS33 [get_ports mmu_page_fault]

## LED[3] = mmu_access_fault
set_property PACKAGE_PIN N14 [get_ports mmu_access_fault]
set_property IOSTANDARD LVCMOS33 [get_ports mmu_access_fault]

## =========================================================================
## Switch Inputs (for debug/control)
## =========================================================================
## SW[0] = cpu_req
set_property PACKAGE_PIN J15 [get_ports cpu_req]
set_property IOSTANDARD LVCMOS33 [get_ports cpu_req]

## SW[1] = cpu_priv_mode
set_property PACKAGE_PIN L16 [get_ports cpu_priv_mode]
set_property IOSTANDARD LVCMOS33 [get_ports cpu_priv_mode]

## SW[3:2] = cpu_access_type[1:0]
set_property PACKAGE_PIN M13 [get_ports {cpu_access_type[0]}]
set_property IOSTANDARD LVCMOS33 [get_ports {cpu_access_type[0]}]
set_property PACKAGE_PIN R15 [get_ports {cpu_access_type[1]}]
set_property IOSTANDARD LVCMOS33 [get_ports {cpu_access_type[1]}]

## =========================================================================
## Timing Constraints
## =========================================================================
## Input delay (relative to clock)
set_input_delay -clock sys_clk -max 3.0 [get_ports cpu_req]
set_input_delay -clock sys_clk -min 0.5 [get_ports cpu_req]

## Output delay
set_output_delay -clock sys_clk -max 3.0 [get_ports mmu_valid]
set_output_delay -clock sys_clk -min 0.5 [get_ports mmu_valid]

## =========================================================================
## Bitstream Generation Settings
## =========================================================================
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
set_property BITSTREAM.CONFIG.SPI_BUSWIDTH 4 [current_design]
