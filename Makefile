# EnviroSense - simulation shortcuts
#   make sim_array   : 8x8 systolic array + requantizer (20 random matmuls)
#   make sim_top     : full multi-hazard chip, 5 disaster scenarios
#   make sim_all     : both
# SIM=icarus (default, open source) or SIM=xcelium / SIM=incisive (Cadence)
SIM ?= icarus
RTL := $(wildcard rtl/*.sv)

ifeq ($(SIM),icarus)
run = mkdir -p build && iverilog -g2012 -o build/$(1) $(RTL) tb/$(1).sv && vvp -n build/$(1)
else ifeq ($(SIM),xcelium)
run = xrun -sv -access +rwc -timescale 1ns/1ps $(RTL) tb/$(1).sv
else
run = irun -sv -access +rwc -timescale 1ns/1ps $(RTL) tb/$(1).sv
endif

.PHONY: sim_array sim_top sim_all clean
sim_array: ; $(call run,tb_systolic_array)
sim_top:   ; $(call run,tb_envirosense_top)
sim_all: sim_array sim_top
clean: ; rm -rf build INCA_libs xcelium.d *.log *.key *.history *.shm
