## =============================================================================
## Constraints : mmu_constraints.xdc
## Project     : Beginner-Friendly Memory Management Unit (MMU) Design
## Target FPGA : Xilinx Artix-7 (Basys 3 / Nexys A7-100T)
## Description :
##   Pin mapping and timing constraints for implementing the beginner MMU
##   on physical FPGA hardware.
## =============================================================================

## -----------------------------------------------------------------------------
## Clock Signal (100 MHz oscillator)
## -----------------------------------------------------------------------------
set_property -dict { PACKAGE_PIN E3    IOSTANDARD LVCMOS33 } [get_ports { clk }];
create_clock -add -name sys_clk_pin -period 10.00 -waveform {0 5} [get_ports { clk }];

## -----------------------------------------------------------------------------
## Reset Button (CPU Reset button on Nexys A7 - active low)
## -----------------------------------------------------------------------------
set_property -dict { PACKAGE_PIN C12   IOSTANDARD LVCMOS33 } [get_ports { rst_n }];

## -----------------------------------------------------------------------------
## Slide Switches - vaddr[15:0] (16 Switches)
## -----------------------------------------------------------------------------
set_property -dict { PACKAGE_PIN J15   IOSTANDARD LVCMOS33 } [get_ports { vaddr[0] }];  # SW0
set_property -dict { PACKAGE_PIN L16   IOSTANDARD LVCMOS33 } [get_ports { vaddr[1] }];  # SW1
set_property -dict { PACKAGE_PIN M13   IOSTANDARD LVCMOS33 } [get_ports { vaddr[2] }];  # SW2
set_property -dict { PACKAGE_PIN R15   IOSTANDARD LVCMOS33 } [get_ports { vaddr[3] }];  # SW3
set_property -dict { PACKAGE_PIN R17   IOSTANDARD LVCMOS33 } [get_ports { vaddr[4] }];  # SW4
set_property -dict { PACKAGE_PIN T18   IOSTANDARD LVCMOS33 } [get_ports { vaddr[5] }];  # SW5
set_property -dict { PACKAGE_PIN U18   IOSTANDARD LVCMOS33 } [get_ports { vaddr[6] }];  # SW6
set_property -dict { PACKAGE_PIN R13   IOSTANDARD LVCMOS33 } [get_ports { vaddr[7] }];  # SW7
set_property -dict { PACKAGE_PIN T8    IOSTANDARD LVCMOS18 } [get_ports { vaddr[8] }];  # SW8 (different bank on Nexys A7)
set_property -dict { PACKAGE_PIN U8    IOSTANDARD LVCMOS18 } [get_ports { vaddr[9] }];  # SW9
set_property -dict { PACKAGE_PIN R16   IOSTANDARD LVCMOS33 } [get_ports { vaddr[10] }]; # SW10
set_property -dict { PACKAGE_PIN T13   IOSTANDARD LVCMOS33 } [get_ports { vaddr[11] }]; # SW11
set_property -dict { PACKAGE_PIN H6    IOSTANDARD LVCMOS33 } [get_ports { vaddr[12] }]; # SW12
set_property -dict { PACKAGE_PIN U12   IOSTANDARD LVCMOS33 } [get_ports { vaddr[13] }]; # SW13
set_property -dict { PACKAGE_PIN U11   IOSTANDARD LVCMOS33 } [get_ports { vaddr[14] }]; # SW14
set_property -dict { PACKAGE_PIN V10   IOSTANDARD LVCMOS33 } [get_ports { vaddr[15] }]; # SW15

## -----------------------------------------------------------------------------
## Push Buttons - Control Inputs
## -----------------------------------------------------------------------------
set_property -dict { PACKAGE_PIN N17   IOSTANDARD LVCMOS33 } [get_ports { enable }];    # BTNC (Center Button)
set_property -dict { PACKAGE_PIN M18   IOSTANDARD LVCMOS33 } [get_ports { wr_access }]; # BTNU (Up Button)

## -----------------------------------------------------------------------------
## LEDs - paddr[15:0] (16 LEDs)
## -----------------------------------------------------------------------------
set_property -dict { PACKAGE_PIN H17   IOSTANDARD LVCMOS33 } [get_ports { paddr[0] }];  # LED0
set_property -dict { PACKAGE_PIN K15   IOSTANDARD LVCMOS33 } [get_ports { paddr[1] }];  # LED1
set_property -dict { PACKAGE_PIN J13   IOSTANDARD LVCMOS33 } [get_ports { paddr[2] }];  # LED2
set_property -dict { PACKAGE_PIN N14   IOSTANDARD LVCMOS33 } [get_ports { paddr[3] }];  # LED3
set_property -dict { PACKAGE_PIN R18   IOSTANDARD LVCMOS33 } [get_ports { paddr[4] }];  # LED4
set_property -dict { PACKAGE_PIN V17   IOSTANDARD LVCMOS33 } [get_ports { paddr[5] }];  # LED5
set_property -dict { PACKAGE_PIN U17   IOSTANDARD LVCMOS33 } [get_ports { paddr[6] }];  # LED6
set_property -dict { PACKAGE_PIN U16   IOSTANDARD LVCMOS33 } [get_ports { paddr[7] }];  # LED7
set_property -dict { PACKAGE_PIN V16   IOSTANDARD LVCMOS33 } [get_ports { paddr[8] }];  # LED8
set_property -dict { PACKAGE_PIN T15   IOSTANDARD LVCMOS33 } [get_ports { paddr[9] }];  # LED9
set_property -dict { PACKAGE_PIN U14   IOSTANDARD LVCMOS33 } [get_ports { paddr[10] }]; # LED10
set_property -dict { PACKAGE_PIN T16   IOSTANDARD LVCMOS33 } [get_ports { paddr[11] }]; # LED11
set_property -dict { PACKAGE_PIN V15   IOSTANDARD LVCMOS33 } [get_ports { paddr[12] }]; # LED12
set_property -dict { PACKAGE_PIN V14   IOSTANDARD LVCMOS33 } [get_ports { paddr[13] }]; # LED13
set_property -dict { PACKAGE_PIN V11   IOSTANDARD LVCMOS33 } [get_ports { paddr[14] }]; # LED14
set_property -dict { PACKAGE_PIN V12   IOSTANDARD LVCMOS33 } [get_ports { paddr[15] }]; # LED15

## -----------------------------------------------------------------------------
## RGB LEDs or High-Speed PMOD pins for Fault Status Indicators
## -----------------------------------------------------------------------------
# We map them to remaining board indicators or PMOD pins if needed, but for simplicity
# let's map them to three specific outputs using the RGB LEDs on the Nexys board:
set_property -dict { PACKAGE_PIN N15   IOSTANDARD LVCMOS33 } [get_ports { page_fault }];  # RGB LED16 Red (indicates page fault)
set_property -dict { PACKAGE_PIN G14   IOSTANDARD LVCMOS33 } [get_ports { prot_fault }];  # RGB LED17 Red (indicates protection fault)
set_property -dict { PACKAGE_PIN R12   IOSTANDARD LVCMOS33 } [get_ports { trans_valid }];  # RGB LED16 Green (indicates valid translation)

## -----------------------------------------------------------------------------
## Configuration and Voltage Properties
## -----------------------------------------------------------------------------
set_property CFGBVS VCCO [current_design]
set_property CONFIG_VOLTAGE 3.3 [current_design]
