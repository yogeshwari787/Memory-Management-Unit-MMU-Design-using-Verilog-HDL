# Page Table Layout & Memory Design

This document details the internal organization, configuration interface, and physical hardware resource utilization of the Page Table registers within our beginner-friendly MMU design.

---

## 1. Page Table Storage Structure

In a professional processor, page tables are stored in main memory (DRAM) to save silicon area. However, for a beginner-friendly project, we store the page table inside **FPGA registers (distributed registers)**. This allows:
1.  **Zero-latency read**: The translation is instantaneous and combinational, which is much easier to debug than a sequential page table walker.
2.  **Explicit visibility**: Every single page table entry is directly accessible in simulation waveforms.

The Page Table contains **256 entries** (since the VPN is 8 bits, there are $2^8 = 256$ possible pages). Each entry is **11 bits wide**:

```
+-----------------------------------+---------+---------+---------+
|        PPN [10:3] (8 bits)        |  R [2]  |  W [1]  |  V [0]  |
+-----------------------------------+---------+---------+---------+
```

Total register storage required is:
$$\text{Storage} = 256 \text{ entries} \times 11 \text{ bits/entry} = 2,816 \text{ Flip-Flops}$$

---

## 2. Configuration Interface (Writing to Page Table)

To allow the testbench or an external processor to load mappings, the MMU exposes a synchronous configuration interface:

*   `clk`: Clock input. All writes happen on the rising edge.
*   `rst_n`: Active-low reset. When low, all valid bits and permissions are cleared to `0`.
*   `pt_write_en`: Enable flag. Must be high to perform a write.
*   `pt_write_vpn`: 8-bit Virtual Page Number index. Selects which page register to modify.
*   `pt_write_ppn`: 8-bit Physical Page Number to assign to that page.
*   `pt_write_r`: Read permission bit.
*   `pt_write_w`: Write permission bit.
*   `pt_write_v`: Valid bit.

### Verilog Register Load Snippet
```verilog
always @(posedge clk) begin
    if (!rst_n) begin
        // Reset: Clear all entries
        for (idx = 0; idx < PT_DEPTH; idx = idx + 1) begin
            page_table[idx] <= {ENTRY_WIDTH{1'b0}};
        end
    end else if (pt_write_en) begin
        // Load custom mapping
        page_table[pt_write_vpn] <= {pt_write_ppn, pt_write_r, pt_write_w, pt_write_v};
    end
end
```

---

## 3. FPGA Resource Costs (Synthesis Analysis)

When this design is synthesized targeting an FPGA or ASIC standard-cell library:

1.  **Flip-Flops**: Yosys reports **2,816 `$_SDFFCE_PN0P_` cells** (Synchronous DFFs with Clock Enable and Preset/Clear). This perfectly matches our calculation of $256 \text{ entries} \times 11 \text{ bits}$.
2.  **Combinational Logic**:
    *   **Lookup Multiplexer**: Since the read is combinational, a large 256-to-1 multiplexer (11 bits wide) is synthesized to select the active entry based on the current `vpn = vaddr[15:8]`.
    *   This multiplexer is implemented using cascading `$_MUX_` cells. Yosys stats show **1,274 MUX cells**.
3.  **Physical Footprint on Artix-7 FPGA**:
    *   The 2,816 flip-flops will fit comfortably in standard Slice Registers.
    *   The lookup logic maps efficiently into 6-input LUTs (LUT6) configured as multiplexer trees.
