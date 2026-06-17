# Screenshots Checklist

## What to Capture for GitHub README and Project Report

Use this checklist to capture all necessary screenshots for your GitHub portfolio.

---

## 1. Code Screenshots

- [ ] **RTL Modules in VS Code**
  - [ ] mmu_top.v — top-level module with port declarations visible
  - [ ] tlb.v — TLB array declarations and hit detection logic
  - [ ] page_table_walker.v — FSM state transitions
  - [ ] permission_checker.v — access type checking logic
  - [ ] lru_controller.v — LRU bit update logic

- [ ] **File Explorer / Project Structure**
  - [ ] VS Code sidebar showing complete directory tree

---

## 2. Simulation Screenshots

- [ ] **Terminal Output — TLB Testbench**
  - [ ] Show all PASS/FAIL results
  - [ ] Capture: `./scripts/simulate.sh tlb`
  - [ ] Highlight: hit/miss, ASID mismatch, flush tests

- [ ] **Terminal Output — PTW Testbench**
  - [ ] Show page table walk results
  - [ ] Capture: `./scripts/simulate.sh ptw`
  - [ ] Highlight: valid walks, page faults

- [ ] **Terminal Output — MMU Top Testbench**
  - [ ] Show full integration test results
  - [ ] Capture: `./scripts/simulate.sh mmu`
  - [ ] Highlight: TLB miss→PTW→refill→hit path

- [ ] **All Tests Pass Summary**
  - [ ] Final summary showing total PASS/FAIL count

---

## 3. Waveform Screenshots (GTKWave)

- [ ] **MMU Top Waveform — Full Translation**
  - Signals to show:
    - [ ] clk, rst_n
    - [ ] cpu_vaddr, cpu_req, cpu_access_type, cpu_priv_mode
    - [ ] cpu_paddr, mmu_valid, mmu_busy
    - [ ] mmu_page_fault, mmu_access_fault
  - Capture showing: TLB miss → PTW walk → mmu_valid → PA output

- [ ] **TLB Waveform — Hit vs Miss**
  - Signals: lookup_vpn, lookup_asid, tlb_hit, hit_ppn, refill_en
  - Show first miss, then hit on same VPN

- [ ] **PTW Waveform — State Machine**
  - Signals: state, mem_addr, mem_en, mem_rdata, ptw_done, ptw_fault
  - Show complete L1→L2 walk sequence

- [ ] **Permission Fault Waveform**
  - Show a store on read-only page → mmu_page_fault asserted

- [ ] **SFENCE.VMA Flush Waveform**
  - Show TLB flush followed by miss on previously-hit entry

---

## 4. Synthesis Screenshots

- [ ] **Yosys Synthesis Output**
  - [ ] Cell count summary (stat output)
  - [ ] Number of flip-flops
  - [ ] Number of logic cells
  - [ ] Memory bits count
  - Capture: `yosys -s scripts/synth.ys`

- [ ] **Vivado Utilization Report** (if FPGA available)
  - [ ] Slice LUTs used
  - [ ] Slice Registers used
  - [ ] Block RAM used
  - [ ] Clock frequency achieved

- [ ] **Vivado Schematic View** (if FPGA available)
  - [ ] RTL schematic showing module hierarchy

---

## 5. Dashboard Screenshot

- [ ] **Full Dashboard View**
  - [ ] Open dashboard.html in browser
  - [ ] Capture full-page screenshot
  - [ ] Show overview section with architecture diagram

- [ ] **Individual Dashboard Sections**
  - [ ] TLB section
  - [ ] PTW section
  - [ ] Permission checker section
  - [ ] Interview prep accordion

---

## 6. GitHub Screenshots

- [ ] **Repository Main Page**
  - [ ] Shows README with project description
  - [ ] File tree visible
  - [ ] Topics/tags visible

- [ ] **Commit History**
  - [ ] Clean, descriptive commit messages

- [ ] **GitHub Pages Dashboard**
  - [ ] Dashboard deployed and accessible via URL

---

## How to Take Screenshots

### macOS
```bash
# Full screen
Cmd + Shift + 3

# Selected area
Cmd + Shift + 4

# Specific window
Cmd + Shift + 4, then Space, then click window
```

### GTKWave Tips
1. Select signals in the signal list
2. Zoom to fit: View → Zoom to Fit or Ctrl+0
3. Add markers for important events
4. File → Export → PNG (or use screenshot)

### Terminal Tips
1. Make terminal window large (full width)
2. Use dark theme for contrast
3. Clear terminal before running (`clear`)
4. Increase font size if text is small

---

## Recommended File Names for Images

```
images/
├── project_structure.png
├── sim_tlb_results.png
├── sim_ptw_results.png
├── sim_mmu_results.png
├── wave_mmu_translation.png
├── wave_tlb_hit_miss.png
├── wave_ptw_fsm.png
├── wave_permission_fault.png
├── wave_sfence_flush.png
├── synth_yosys_stats.png
├── synth_vivado_util.png
├── dashboard_overview.png
├── dashboard_tlb.png
├── github_repo.png
└── github_commits.png
```

---
*This document is part of the MMU Design using Verilog HDL project.*
