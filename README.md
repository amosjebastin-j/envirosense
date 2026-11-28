# EnviroSense: Multi-Hazard Edge-AI Accelerator SoC

**A custom low-power chip for disaster early warning: it senses locally, detects multiple hazards with on-chip AI, reasons about how disasters trigger each other, and sends only alerts, so it keeps working when networks fail.**

Designed in SystemVerilog and implemented through the **Cadence RTL-to-GDSII flow** (Incisive → Genus → Innovus) on a **90 nm** standard-cell library.

![EnviroSense overview](docs/images/system_overview.png)

---

## Highlights

| | |
|---|---|
| **AI engine** | 8×8 INT8 output-stationary systolic array, 64 MAC/cycle, **12.8 GOPS @ 100 MHz** |
| **Physical design** | Taken to a routed **GDSII** layout in Cadence Innovus: **0 DRC violations**, clean connectivity |
| **Timing** | **100 MHz setup met after routing** (WNS +0.037 ns, 0 violating paths) |
| **Power** | **17.2 mW** post-route (0.9 V, slow corner) · clock gating cuts synthesis power by **6.5%** |
| **Multi-hazard logic** | Seismic P-wave trigger, hardware-priority scheduler, temporal tile skipping, cascade risk engine |
| **Verification** | Self-checking testbenches: 20 random matrix multiplies + 5 disaster scenarios, all passing |

---

## The problem

Floods, cyclones, landslides, earthquakes, wildfires and heatwaves hit India every year, and they **cascade**: a cyclone brings extreme rain, rain triggers floods and landslides. Most monitoring watches each hazard separately and depends on central servers, so local warnings are late and stop when the network goes down.

EnviroSense puts the intelligence **on the node**: one chip that reads camera and sensor data, runs AI locally, raises the risk of follow-on disasters early, and only transmits alerts.

---

## Architecture

![Architecture](docs/images/architecture.png)

| Block | File | What it does | Why it matters |
|---|---|---|---|
| Processing element | [`rtl/pe.sv`](rtl/pe.sv) | INT8 × INT8 multiply, INT32 accumulate | Building block of the AI engine |
| Systolic array | [`rtl/systolic_array.sv`](rtl/systolic_array.sv) | 8×8 output-stationary array with built-in input skew and a read-out mux | Runs the CNN layers of the hazard models: 64 MACs per cycle |
| Requantizer | [`rtl/requant.sv`](rtl/requant.sv) | INT32 + bias → INT8 with power-of-two scaling, rounding, ReLU, saturation | Matches quantised (INT8) model inference bit-exactly, with no dividers |
| STA/LTA seismic trigger | [`rtl/sta_lta_trigger.sv`](rtl/sta_lta_trigger.sv) | Short-term / long-term average detector with warm-up arming | Always-on earthquake P-wave detection at near-zero cost |
| Hazard scheduler | [`rtl/hazard_scheduler.sv`](rtl/hazard_scheduler.sv) | Fixed-priority, preemptive at tile boundaries; measures earthquake wait time | Seconds-critical earthquake alerts never wait behind slower tasks |
| Tile change detector | [`rtl/tile_change_detector.sv`](rtl/tile_change_detector.sv) | Sum of absolute differences per 16×16 tile vs. reference frame | Skips unchanged CCTV regions, so the AI engine works only where the scene changes |
| Cascade risk engine | [`rtl/cascade_risk_engine.sv`](rtl/cascade_risk_engine.sv) | Programmable 6×6 hazard-interaction matrix → Normal / Watch / Warning / Critical | Raises follow-on risk early (e.g. earthquake + heavy rain → landslide Critical) |
| Top level | [`rtl/envirosense_top.sv`](rtl/envirosense_top.sv) | Integrates all blocks behind a 32-bit register interface + IRQ | Ready to attach to a host CPU (RISC-V / ARM) |

**Hazards:** 0 earthquake · 1 flood · 2 landslide · 3 wildfire · 4 cyclone · 5 heatwave

---

## Results

### Synthesis: Cadence Genus 17.2, gpdk090 slow corner, 100 MHz

| Design | Cells | Flip-flops | Cell area | Power | Timing |
|---|---:|---:|---:|---:|---|
| 8×8 array, baseline | 25,171 | 3,392 | 226,608 µm² | 24.43 mW | met, 0 violations |
| 8×8 array, **clock-gated** | 19,318 | 3,392 (+2 ICG) | **207,824 µm² (−8.3%)** | **22.85 mW (−6.5%)** | met, 0 violations |

Reports: [`asic/reports/synthesis/`](asic/reports/synthesis/)

### Place and route: Cadence Innovus 17.1

| Metric | Result |
|---|---|
| Floorplan | Square core, 70% target utilisation, VDD/VSS core ring (M8/M9) + M8 stripes |
| Clock tree | CCOpt with CLKBUF/CLKINV cells, 0.4 ns max transition, 0.15 ns skew target |
| Setup timing (post-route, OCV) | **WNS +0.037 ns · TNS 0 · 0 / 3,424 paths violating** |
| Hold timing (post-route, OCV) | WNS −0.127 ns · 694 paths: hold fixing in progress (improved from 3,392) |
| DRC | **0 violations** |
| Connectivity | **No problems or warnings** |
| Total power | **17.2 mW** (internal 11.81 · switching 4.33 · leakage 1.06 mW), clock tree 1.17 mW |
| Instances | 25,879 (incl. CTS buffers) |
| GDSII | Generated with the standard-cell layouts merged (37 MB; not committed, see below) |

Reports: [`asic/reports/pnr/`](asic/reports/pnr/)

> Power figures use the tools' default (vectorless) switching activity. Activity-annotated power from simulation is planned.

<table>
<tr>
<td><img src="docs/images/layout_placed.png" alt="Placed layout"></td>
<td><img src="docs/images/layout_routed_full.png" alt="Routed layout"></td>
</tr>
<tr>
<td align="center">After placement and power grid</td>
<td align="center">After clock tree and routing</td>
</tr>
</table>

### Simulation

| Testbench | Simulator | Result |
|---|---|---|
| [`tb/tb_systolic_array.sv`](tb/tb_systolic_array.sv): 20 random INT8 matmuls (8×16×8) incl. corner values + requantizer checks | **Cadence Incisive 15.2**, Icarus Verilog | ✅ PASS ([log](sim/logs/incisive_tb_systolic_array.log)) |
| [`tb/tb_envirosense_top.sv`](tb/tb_envirosense_top.sv): 5 disaster scenarios | Icarus Verilog | ✅ PASS ([log](sim/logs/icarus_tb_envirosense_top.log)) |

System scenarios checked:

1. **Background noise:** 800 samples, no false earthquake trigger
2. **Heavy rain:** landslide risk raised to *Watch* by the flood score (60 → 85)
3. **Earthquake P-wave:** detected within **2 samples**
4. **Preemption:** running flood task preempted; earthquake task granted after **2 cycles**; landslide escalated to *Critical*; alert + IRQ raised
5. **Temporal sparsity:** static tile skipped (SAD 159), changed tile sent to the AI engine (SAD 21,640)

![Simulation waveform](docs/images/sim_waveform_pe00.png)

---

## Repository layout

```
envirosense/
├── rtl/                 SystemVerilog design (8 modules)
├── tb/                  Self-checking testbenches
├── asic/
│   ├── constraints.sdc  Timing constraints (100 MHz)
│   ├── genus.tcl        Synthesis
│   ├── genus_cg.tcl     Synthesis with clock gating
│   ├── mmmc.tcl         Multi-mode multi-corner setup (slow / fast)
│   ├── innovus.tcl      Floorplan → place → CTS → route → signoff → GDSII
│   └── reports/         Synthesis and place-and-route reports
├── sim/logs/            Simulation logs
├── docs/images/         Architecture, waveforms, layouts
└── Makefile             Simulation shortcuts
```

## How to run

**Simulation (open source)**
```bash
make sim_array      # systolic array + requantizer
make sim_top        # full chip, 5 disaster scenarios
```
**Simulation (Cadence)**
```bash
make sim_all SIM=incisive      # or SIM=xcelium
```
**Synthesis and place-and-route (Cadence)**
```bash
cd asic
genus -f genus.tcl -log logs/genus.log                       # TOP defaults to systolic_array
innovus -files innovus.tcl -log logs/innovus.log
# full chip:  setenv TOP envirosense_top  (csh)  /  export TOP=envirosense_top  (bash)
```
Library paths in the scripts point to the Cadence gpdk090 install (`/home/install/FOUNDRY/digital/90nm/dig/`); change them for your installation.

---

## Status and roadmap

| Stage | AI engine (8×8 array) | Full EnviroSense chip |
|---|---|---|
| RTL | ✅ | ✅ |
| Functional simulation | ✅ Cadence + Icarus | ✅ Icarus · Cadence run pending |
| Synthesis | ✅ baseline + clock gating | ⏳ |
| Place and route | ✅ | ⏳ |
| DRC / connectivity | ✅ clean | ⏳ |
| Setup timing @ 100 MHz | ✅ | ⏳ |
| Hold timing | ⏳ 694 paths (separate hold clock uncertainty + further hold fixing) | ⏳ |
| GDSII | ✅ | ⏳ |

**Next:** close hold timing · full-chip synthesis and P&R · UVM verification environment with coverage · INT8 hazard models trained on public datasets (STEAD, Sen1Floods11, ATLANTIS, D-Fire) · activity-based power · control-room dashboard and phone alerts.

---

## Not in this repository

The foundry/PDK data (`.lib`, `.lef`, `.gds` cell libraries), the merged chip GDSII and the Innovus design databases are **not committed**: they contain licensed library data. All results can be reproduced with the scripts on a licensed Cadence installation.

## Team

| | |
|---|---|
| **Angeline Malarvizhi S** | Team lead, AI/ML and system integration |
| **Amos Jebastin J** | Hardware, RTL and physical design |

B.E. Electronics Engineering (VLSI Design and Technology), R.M.K College of Engineering and Technology, Tamil Nadu.

## Acknowledgements

- **Dr. M. Subadra**, Professor and Head, Department of ECE (VDAT), R.M.K College of Engineering and Technology, for guidance
- **Department of ECE, College of Engineering Guindy, Anna University**, for access to the Cadence tool facilities
