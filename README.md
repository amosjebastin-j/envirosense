<div align="center">

# EnviroSense

### Multi-Hazard Edge-AI Accelerator SoC for Disaster Early Warning

*One custom chip that senses locally, detects multiple hazards with on-chip AI, reasons about how disasters trigger each other, and keeps warning people when networks fail.*

![SystemVerilog](https://img.shields.io/badge/RTL-SystemVerilog-1f6feb)
![Cadence](https://img.shields.io/badge/Flow-Cadence%20Genus%20%7C%20Innovus-c8102e)
![Node](https://img.shields.io/badge/Technology-90%20nm-6e40c9)
![Status](https://img.shields.io/badge/AI%20engine-RTL%20%E2%86%92%20GDSII-2ea043)
![Simulation](https://img.shields.io/badge/Simulation-PASS-2ea043)

| **100 MHz** | **17.2 mW** | **12.8 GOPS** | **0 DRC** | **−8.3% area** |
|:---:|:---:|:---:|:---:|:---:|
| setup met after routing | post-route power | 64 INT8 MACs per cycle | violations in the layout | with clock gating |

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

### Synthesis

<sub>Cadence Genus 17.2 · gpdk090 slow corner · 100 MHz</sub>

| Design | Cells | Flip-flops | Cell area | Power | Timing |
|---|---:|---:|---:|---:|:---:|
| 8×8 array, baseline | 25,171 | 3,392 | 226,608 µm² | 24.43 mW | ✅ met |
| 8×8 array, clock-gated | 19,318 | 3,392 + 2 ICG | **207,824 µm²** (−8.3%) | **22.85 mW** (−6.5%) | ✅ met |

Reports: [`asic/reports/synthesis`](asic/reports/synthesis)

### Place and route

<sub>Cadence Innovus 17.1 · gpdk090 · 100 MHz</sub>

| Metric | Result |
|---|---|
| Floorplan | Square core, 70% target utilisation, VDD/VSS ring on M8/M9 + M8 stripes |
| Clock tree | CCOpt, CLKBUF/CLKINV cells, 0.4 ns max transition, 0.15 ns skew target |
| Setup timing (post-route, OCV) | ✅ **WNS +0.037 ns · TNS 0 · 0 of 3,424 paths violating** |
| Hold timing (post-route, OCV) | 🔧 WNS −0.127 ns, 694 paths remaining (reduced from 3,392) |
| DRC | ✅ **0 violations** |
| Connectivity | ✅ **No problems or warnings** |
| Power | **17.2 mW**: internal 11.81 · switching 4.33 · leakage 1.06 mW; clock tree 1.17 mW |
| Instances | 25,879 including clock-tree buffers |
| GDSII | ✅ Generated with standard-cell layouts merged |

Reports: [`asic/reports/pnr`](asic/reports/pnr)

<p align="center">
  <img src="docs/images/layout_placed.png" alt="Placed layout" width="46%">
  &nbsp;&nbsp;
  <img src="docs/images/layout_routed_full.png" alt="Routed layout" width="46%">
</p>
<p align="center">
  <sub><i><b>Left:</b> after placement and power grid &nbsp;·&nbsp; <b>Right:</b> after clock tree synthesis and routing (Cadence Innovus, 90 nm)</i></sub>
</p>

> Power is reported with the tools' default (vectorless) switching activity. Activity-annotated power from simulation is on the roadmap.

---

## Verification

| Testbench | Simulator | Result |
|---|---|:---:|
| [`tb_systolic_array.sv`](tb/tb_systolic_array.sv): 20 random INT8 matrix multiplies (8×16×8) with corner values + requantizer checks | Cadence Incisive 15.2 · Icarus Verilog | ✅ [PASS](sim/logs/incisive_tb_systolic_array.log) |
| [`tb_envirosense_top.sv`](tb/tb_envirosense_top.sv): five disaster scenarios on the full chip | Icarus Verilog | ✅ [PASS](sim/logs/icarus_tb_envirosense_top.log) |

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
│   ├── constraints.sdc   Timing constraints (100 MHz)
│   ├── genus.tcl         Synthesis
│   ├── genus_cg.tcl      Synthesis with clock gating
│   ├── mmmc.tcl          Multi-mode multi-corner setup
│   ├── innovus.tcl       Floorplan → place → CTS → route → signoff → GDSII
│   └── reports/          Synthesis and place-and-route reports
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
genus -f genus.tcl -log logs/genus.log           # TOP defaults to systolic_array
innovus -files innovus.tcl -log logs/innovus.log
# full chip: export TOP=envirosense_top  (bash)  /  setenv TOP envirosense_top  (csh)
```

Library paths point to the Cadence gpdk090 installation (`/home/install/FOUNDRY/digital/90nm/dig/`); adjust them for your setup.

---

## Roadmap

| Stage | AI engine | Full chip |
|---|:---:|:---:|
| RTL | ✅ | ✅ |
| Functional simulation | ✅ | ✅ |
| Synthesis | ✅ | ⏳ |
| Place and route | ✅ | ⏳ |
| DRC / connectivity | ✅ | ⏳ |
| Setup timing @ 100 MHz | ✅ | ⏳ |
| Hold timing closure | 🔧 | ⏳ |
| GDSII | ✅ | ⏳ |

**Coming next**
- [ ] Hold-timing closure on the AI engine
- [ ] Full-chip synthesis, place and route, GDSII
- [ ] UVM verification environment with functional coverage
- [ ] INT8 hazard models trained on public datasets (STEAD, Sen1Floods11, ATLANTIS, D-Fire)
- [ ] Activity-annotated power analysis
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
