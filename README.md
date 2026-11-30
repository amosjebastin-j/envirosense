<div align="center">

# EnviroSense

### Multi-Hazard Edge-AI Accelerator SoC for Disaster Early Warning

*One custom chip that senses locally, detects multiple hazards with on-chip AI, reasons about how disasters trigger each other, and keeps warning people when networks fail.*

![SystemVerilog](https://img.shields.io/badge/RTL-SystemVerilog-1f6feb)
![Cadence](https://img.shields.io/badge/Flow-Cadence%20Genus%20%7C%20Innovus-c8102e)
![Node](https://img.shields.io/badge/Technology-90%20nm-6e40c9)
![Status](https://img.shields.io/badge/Full%20chip-RTL%20%E2%86%92%20GDSII-2ea043)
![Signoff](https://img.shields.io/badge/Timing%20%7C%20DRC-clean-2ea043)
![Simulation](https://img.shields.io/badge/Simulation-PASS-2ea043)

| **100 MHz** | **0 / 0** | **21.7 mW** | **0.42 mm²** | **0 DRC** | **12.8 GOPS** |
|:---:|:---:|:---:|:---:|:---:|:---:|
| full chip, post-route | setup / hold violations | post-route power | die area | violations in the layout | 64 INT8 MACs per cycle |

<br>

<img src="docs/images/system_overview.png" alt="EnviroSense overview" width="90%">

<sub><i>EnviroSense at a glance: sensors in, on-chip AI and cascade reasoning, alerts out</i></sub>

</div>

---

## Contents

- [Why EnviroSense](#why-envirosense)
- [Architecture](#architecture)
- [Design flow](#design-flow)
- [Results](#results)
- [Verification](#verification)
- [Repository layout](#repository-layout)
- [Getting started](#getting-started)
- [Roadmap](#roadmap)
- [Authors](#authors)

---

## Why EnviroSense

Floods, cyclones, landslides, earthquakes, wildfires and heatwaves strike India every year, and they **cascade**: a cyclone brings extreme rain, and rain triggers floods and landslides. Today most systems:

- monitor each hazard **separately**, so the chain between disasters is missed
- send raw data to **central servers**, so warnings stop when towers and power fail
- are too **power-hungry** for battery or solar nodes at remote rivers, hills and forests

EnviroSense moves the intelligence onto the node itself: a low-power chip that runs AI locally, raises the risk of follow-on disasters early, and transmits only alerts.

---

## Architecture

<p align="center">
  <img src="docs/images/architecture.png" alt="Architecture" width="88%">
  <br>
  <sub><i>Block diagram: inputs on the left, the EnviroSense SoC in the centre, alert outputs on the right</i></sub>
</p>

| Block | Source | Function | Why it matters |
|---|---|---|---|
| **Systolic array** | [`systolic_array.sv`](rtl/systolic_array.sv), [`pe.sv`](rtl/pe.sv) | 8×8 output-stationary INT8 array with built-in input skew | Runs the CNN layers of every hazard model, 64 MACs per cycle |
| **Requantizer** | [`requant.sv`](rtl/requant.sv) | INT32 + bias → INT8 with shift, rounding, ReLU, saturation | Bit-exact quantised inference without dividers |
| **Seismic trigger** | [`sta_lta_trigger.sv`](rtl/sta_lta_trigger.sv) | STA/LTA P-wave detector with warm-up arming | Always-on earthquake detection at near-zero cost |
| **Hazard scheduler** | [`hazard_scheduler.sv`](rtl/hazard_scheduler.sv) | Fixed-priority, preemptive at tile boundaries | Earthquake alerts never wait behind slower tasks |
| **Tile change detector** | [`tile_change_detector.sv`](rtl/tile_change_detector.sv) | Sum of absolute differences per 16×16 tile | Skips unchanged CCTV regions to save compute and power |
| **Cascade risk engine** | [`cascade_risk_engine.sv`](rtl/cascade_risk_engine.sv) | Programmable 6×6 hazard-interaction matrix | Escalates follow-on risk, e.g. earthquake + rain → landslide **Critical** |
| **Top level** | [`envirosense_top.sv`](rtl/envirosense_top.sv) | 32-bit register interface + interrupt | Attaches to a host CPU (RISC-V / ARM) |

**Hazards:** earthquake · flood · landslide · wildfire · cyclone · heatwave

**Alert levels:** Normal → Watch → Warning → Critical, with confidence

---

## Design flow

```mermaid
flowchart LR
    A[SystemVerilog RTL] --> B[Simulation<br/>Cadence Incisive]
    B --> C[Synthesis<br/>Cadence Genus]
    C --> D[Floorplan + Power grid<br/>Innovus]
    D --> E[Placement]
    E --> F[Clock tree<br/>CCOpt]
    F --> G[Routing]
    G --> H[Signoff<br/>STA · DRC · power]
    H --> I[GDSII]
```

---

## Results

Two designs were taken through the complete Cadence flow on the gpdk090 (90 nm) library at 100 MHz: the **AI engine** (8×8 systolic array) on its own, and the **full EnviroSense chip** (`envirosense_top`).

### Signoff summary

<sub>Cadence Innovus 17.1 · post-route · on-chip variation with CPPR · slow corner for setup, fast corner for hold</sub>

| Metric | AI engine | Full chip |
|---|:---:|:---:|
| Setup WNS / violating paths | ✅ +0.037 ns / 0 of 3,424 | ✅ **+0.004 ns / 0 of 4,633** |
| Hold WNS / violating paths | ✅ +0.023 ns / 0 | ✅ **+0.004 ns / 0** |
| DRC | ✅ 0 | ✅ **0** |
| Connectivity | ✅ no problems | ✅ **no problems** |
| Design-rule violations (cap / tran / fanout) | 1 max-cap at −0.000 pF (negligible) | ✅ **0** |
| Total power | 20.92 mW | **21.71 mW** |
| Die size | — | **652.5 × 648.2 µm (0.42 mm²)** |
| Core utilisation | 86.7% | 73.3% |
| GDSII | ✅ | ✅ |

Full-chip power breakdown: internal 14.65 mW · switching 5.74 mW · leakage 1.32 mW. Total routed wire length: 935 mm.

Reports: [`asic/reports/pnr/full_chip`](asic/reports/pnr/full_chip) · [`asic/reports/pnr/ai_engine`](asic/reports/pnr/ai_engine)

<p align="center">
  <img src="docs/images/layout_full_chip.png" alt="Full chip layout" width="48%">
  &nbsp;&nbsp;
  <img src="docs/images/layout_ai_engine_signoff.png" alt="AI engine layout" width="43%">
</p>
<p align="center">
  <sub><i><b>Left:</b> full EnviroSense chip, routed and signed off &nbsp;·&nbsp; <b>Right:</b> AI engine (8×8 systolic array) after hold-timing closure (Cadence Innovus, 90 nm)</i></sub>
</p>

### Synthesis

<sub>Cadence Genus 17.2 · gpdk090 slow corner · 100 MHz</sub>

| Design | Cells | Flip-flops | Cell area | Power | Timing |
|---|---:|---:|---:|---:|:---:|
| AI engine, baseline | 25,171 | 3,392 | 226,608 µm² | 24.43 mW | ✅ met |
| AI engine, clock-gated | 19,318 | 3,392 + 2 ICG | **207,824 µm²** (−8.3%) | **22.85 mW** (−6.5%) | ✅ met |
| **Full chip** | **31,273** | **3,858** | **274,223 µm²** | **29.83 mW** | ✅ met (+0.5 ns slack) |

The complete multi-hazard layer (seismic trigger, scheduler, tile detector, cascade risk engine and register interface) adds only **21% area** on top of the AI engine.

Reports: [`asic/reports/synthesis/full_chip`](asic/reports/synthesis/full_chip) · [`asic/reports/synthesis/ai_engine`](asic/reports/synthesis/ai_engine)

### Timing closure notes

- **Clock tree:** CCOpt with explicit CLKBUF / CLKINV cell lists, 0.4 ns max transition, 0.15 ns skew target.
- **Hold:** a realistic hold uncertainty (0.05 ns, separate from the 0.2 ns setup margin) plus delay-cell hold fixing closed all hold paths; this raised AI-engine power from 17.2 to 20.9 mW.
- **Fillers** are inserted after optimisation so hold fixing has room to place delay cells.

> Power is reported with the tools' default (vectorless) switching activity. Activity-annotated power from simulation is on the roadmap.

---

## Verification

| Testbench | Simulator | Result |
|---|---|:---:|
| [`tb_systolic_array.sv`](tb/tb_systolic_array.sv): 20 random INT8 matrix multiplies (8×16×8) with corner values + requantizer checks | Cadence Incisive 15.2 · Icarus Verilog | ✅ [PASS](sim/logs/incisive_tb_systolic_array.log) |
| [`tb_envirosense_top.sv`](tb/tb_envirosense_top.sv): five disaster scenarios on the full chip | **Cadence Incisive 15.2** · Icarus Verilog | ✅ [PASS](sim/logs/incisive_tb_envirosense_top.log) |

| # | Scenario | Outcome |
|:-:|---|---|
| 1 | 800 samples of background noise | No false earthquake trigger |
| 2 | Heavy rain (flood score 100) | Landslide risk raised to **Watch** (60 → 85) |
| 3 | Earthquake P-wave | Detected within **2 samples** |
| 4 | Earthquake during a flood task | Flood task preempted, earthquake served in **2 cycles**, landslide escalated to **Critical**, alert + IRQ |
| 5 | Static vs. changed camera tile | Static tile skipped (SAD 159), changed tile processed (SAD 21,640) |

<p align="center">
  <img src="docs/images/sim_waveform_pe00.png" alt="Processing element waveform" width="90%">
  <br>
  <sub><i>Cadence SimVision: processing element PE[0][0] inputs and accumulator, with the requantizer saturating to 127</i></sub>
</p>

---

## Repository layout

```
envirosense/
├── rtl/                  SystemVerilog design (8 modules)
├── tb/                   Self-checking testbenches
├── asic/
│   ├── constraints.sdc   Timing constraints (100 MHz, separate setup / hold margins)
│   ├── genus.tcl         Synthesis
│   ├── genus_cg.tcl      Synthesis with clock gating
│   ├── mmmc.tcl          Multi-mode multi-corner setup
│   ├── innovus.tcl       Floorplan → place → CTS → route → signoff → GDSII
│   └── reports/          Synthesis and place-and-route reports (ai_engine/, full_chip/)
├── sim/logs/             Simulation logs
├── docs/images/          Architecture, waveforms, layouts
└── Makefile              Simulation shortcuts
```

---

## Getting started

**Simulate (open source)**
```bash
make sim_array        # systolic array + requantizer
make sim_top          # full chip, five disaster scenarios
```

**Simulate (Cadence)**
```bash
make sim_all SIM=incisive        # or SIM=xcelium
```

**Synthesise and implement (Cadence)**
```bash
cd asic
export TOP=envirosense_top                       # csh: setenv TOP envirosense_top
genus   -f genus.tcl      -log logs/genus.log        # synthesis -> outputs/${TOP}_netlist.v
innovus -files innovus.tcl -log logs/innovus.log     # floorplan -> place -> CTS -> route -> signoff -> GDSII
# without TOP set, both scripts build the AI engine (systolic_array) only
```

Library paths point to the Cadence gpdk090 installation (`/home/install/FOUNDRY/digital/90nm/dig/`); adjust them for your setup.

---

## Roadmap

| Stage | AI engine | Full chip |
|---|:---:|:---:|
| RTL | ✅ | ✅ |
| Functional simulation (Cadence) | ✅ | ✅ |
| Synthesis | ✅ | ✅ |
| Place and route | ✅ | ✅ |
| DRC / connectivity | ✅ | ✅ |
| Setup timing @ 100 MHz | ✅ | ✅ |
| Hold timing | ✅ | ✅ |
| GDSII | ✅ | ✅ |

**Coming next**
- [ ] INT8 hazard models trained on public datasets (STEAD, Sen1Floods11, ATLANTIS, D-Fire), verified bit-exact on the RTL
- [ ] Measured tile-skip savings on real CCTV footage
- [ ] UVM verification environment with functional coverage
- [ ] Activity-annotated power analysis
- [ ] Physical verification with foundry DRC / LVS decks
- [ ] Control-room dashboard and offline phone alerts

---

## Note on foundry data

Library files (`.lib`, `.lef`, `.gds`), the merged chip GDSII and the Innovus design databases are not included because they contain licensed foundry data. Every result here can be reproduced with the scripts on a licensed Cadence installation.

---

## Authors

**Angeline Malarvizhi S** · **Amos Jebastin J**

B.E. Electronics Engineering (VLSI Design and Technology), R.M.K College of Engineering and Technology, Tamil Nadu

## Acknowledgements

- **Dr. M. Subadra**, Professor and Head, Department of ECE (VDAT), R.M.K College of Engineering and Technology, for guidance
- **Department of ECE, College of Engineering Guindy, Anna University**, for access to the Cadence tool facilities
