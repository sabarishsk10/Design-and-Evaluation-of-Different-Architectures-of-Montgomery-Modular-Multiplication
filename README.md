# Design-and-Evaluation-of-Different-Architectures-of-Montgomery-Modular-Multiplication

# Design and Evaluation of Different Architectures of Montgomery Modular Multiplication

VLSI Project | Dept. of Electronics and Communication Engineering
**Indian Institute of Information Technology, Design and Manufacturing (IIITDM) Kurnool**

| | |
|---|---|
| **Authors** | Godson David N (124EC0047), Sabarish Kumaran (124EC0050) |
| **Guide** | Dr. P. Ranga Babu, Associate Professor, Dept. of ECE, IIITDM Kurnool |

---

## Overview

Modular multiplication is the dominant operation in public-key cryptosystems such as RSA. Montgomery's algorithm replaces its costly division with shifts and additions, which suits hardware well.

This project implements and compares **four radix-2 Montgomery modular multipliers** in Verilog for **8-bit operands**:

| Design | Description |
|---|---|
| **Basic** | Binary intermediate result, carry-propagate adder, final conditional subtraction |
| **IOCS** | Intermediate-Operand Carry-Save: intermediate result `S` kept in carry-save form, CPA at the end |
| **AOCS** | All-Operand Carry-Save: `A`, `B` and `S` all in carry-save form, no CPA needed |
| **IOCS_New** | SCS-MM-New of Kuang et al.: operand pre-computation, configurable CSA (CCSA), iteration skipping |

The IOCS, AOCS and IOCS_New designs follow the architectures studied by Kavyashree and Uma [1] and Kuang et al. [2].

Each design was:

- Written in synthesisable Verilog
- Verified against an independent modular-multiplication model (504–505 directed and random vectors each, **0 mismatches**)
- Measured for clock cycles per multiplication
- Synthesised in **Cadence Genus** (45 nm gsclib045, 2.0 ns clock) for area and critical-path comparison

## Algorithm

Montgomery multiplication computes `S = A × B × R⁻¹ mod N`, with `R = 2^k > N` and `gcd(R, N) = 1`. The radix-2 version processes one bit of `A` per iteration:

```
q_i = (S_0 + A_i * B_0) mod 2
S   = (S + A_i * B + q_i * N) / 2
```

The carry-save designs use `k + 2` iterations (Walter [4]) so the final subtraction can be removed.

## Repository Structure

| File / Folder | Purpose |
|---|---|
| `mmm_basic.v` | Basic radix-2 multiplier |
| `mmm_iocs.v` | IOCS multiplier |
| `mmm_aocs.v` | AOCS multiplier |
| `mmm_iocs_new.v` | IOCS_New multiplier (parameter `K`) |
| `tb_mmm_basic.v` | Testbench for the basic multiplier |
| `tb_mmm_iocs.v` | Testbench for IOCS |
| `tb_mmm_aocs.v` | Testbench for AOCS |
| `tb_mmm_iocs_new.v` | Testbench for IOCS_New |
| `Results_final/` | Genus area, timing and schematic screenshots |

All modules share the same interface: `clk`, `reset` (synchronous, active-high), `input_rdy`, `A`, `B`, `N`, output `s` and a registered `done` flag.

### Synthesis

Synthesis was run in Cadence Genus Synthesis Solution 21.14 (legacy UI) with the following setup:

| Item | Setting |
|---|---|
| Library | `fast_vdd1v0` (45 nm gsclib045), `PVT_1P1V_0C` |
| Clock | 2.0 ns (500 MHz) |
| Wireload | enclosed |
| Reports | `report_gates`, `report_timing` |

## Results

### Functional verification

| Testbench | Check | Vectors | Mismatches |
|---|---|---|---|
| `tb_mmm_basic.v` | `s · 2^8 mod N = A × B mod N`, `s < N` | 504 | 0 |
| `tb_mmm_iocs.v` | `s · 2^10 mod N = A × B mod N`, `s < 2N` | 504 | 0 |
| `tb_mmm_aocs.v` | `(SS + SC) · 2^10 mod N = A × B mod N` (random carry-save splits) | 504 | 0 |
| `tb_mmm_iocs_new.v` | `s · 2^10 mod N = A × B mod N` | 505 | 0 |

Each testbench uses 4–5 directed corner cases plus 500 random vectors with an odd random `N ≥ 3` and `A, B < N`.

### Clock cycles per 8-bit multiplication

| Design | Min | Avg | Max |
|---|---|---|---|
| Basic | 9 | 9 | 9 |
| IOCS | 12 | 12 | 12 |
| AOCS | 11 | 11 | 11 |
| IOCS_New | 11 | 15.7 | 21 |

IOCS_New is not fixed-time: its cycle count depends on the operands because of iteration skipping and variable-length merge phases.

### Area and timing (2.0 ns clock)

| Design | Cells | Area (µm²) | Worst path (ps) | Slack (ps) |
|---|---|---|---|---|
| IOCS | 333 | 834.48 | 448 | +1552 |
| AOCS | 583 | 1411.78 | 422 | +1578 |
| IOCS_New | 360 | 1123.81 | 404 | +1596 |

The basic multiplier's Genus gate-count report (Figure 3 in the report) shows 268 cells and 751.716 µm². Its timing figures are not tabulated in the report.

### Execution time and area-time product

| Design | Avg. cycles | Time (ns) | ATP (µm²·ns) |
|---|---|---|---|
| IOCS | 12 | 5.38 | 4486 |
| AOCS | 11 | 4.64 | 6553 |
| IOCS_New | 15.7 | 6.36 | 7147 |

## Key Findings

- **Critical path:** IOCS_New (404 ps) < AOCS (422 ps) < IOCS (448 ps).
- **Area:** IOCS < IOCS_New < AOCS. AOCS is largest because it stores operands in carry-save form and needs a third CSA level.
- **Trends match the literature** [1, 2] for critical path and area.
- **IOCS_New's cycle advantage does not appear at 8 bits.** Its fixed overhead (operand pre-computation, two merge phases, format conversion) is large compared with an 8-iteration loop. The advantage is expected for large operands such as 1024-bit RSA.
- At 8 bits, **IOCS has the lowest area-time product** among the carry-save designs.

## Future Work

- Parameterise all designs in `K` and synthesise at 32, 128 and 1024 bits
- Sweep the clock to find each design's minimum period
- Narrow the control counters to `⌈log2(K + 5)⌉` bits
- Add switching-activity power analysis and Innovus layout
- Add a constant-time mode to IOCS_New, or use IOCS/AOCS where fixed timing is required

## References

1. S. Kavyashree and B. V. Uma, "Design and implementation of different architectures of Montgomery modular multiplication," in *Proc. 2nd IEEE Int. Conf. RTEICT*, India, May 2017, pp. 1101–1105.
2. S.-R. Kuang, K.-Y. Wu and R.-Y. Lu, "Low-cost high-performance VLSI architecture for Montgomery modular multiplication," *IEEE Trans. VLSI Systems*, vol. 24, no. 2, Feb. 2016. https://doi.org/10.1109/TVLSI.2015.2409113
3. P. L. Montgomery, "Modular multiplication without trial division," *Mathematics of Computation*, vol. 44, no. 170, pp. 519–521, Apr. 1985.
4. C. D. Walter, "Montgomery exponentiation needs no final subtractions," *Electronics Letters*, vol. 35, no. 21, pp. 1831–1832, Oct. 1999.
5. Y. S. Kim, W. S. Kang and J. R. Choi, "Asynchronous implementation of 1024-bit modular processor for RSA cryptosystem," in *Proc. 2nd IEEE Asia-Pacific Conf. ASIC*, Aug. 2000, pp. 187–190.
6. C. McIvor, M. McLoone and J. V. McCanny, "Modified Montgomery modular multiplication and RSA exponentiation techniques," *IEE Proc. – Comput. Digit. Techn.*, vol. 151, no. 6, pp. 402–408, Nov. 2004.
