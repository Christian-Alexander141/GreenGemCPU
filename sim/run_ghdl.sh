#!/bin/sh
# GreenGemCPU - GHDL-Simulationsskript
# Assembliert die Testprogramme und fuehrt alle Testbenches aus.
# Aufruf: sh sim/run_ghdl.sh   (aus dem Repo-Root)
set -e
cd "$(dirname "$0")/.."
WORK=sim/work
mkdir -p "$WORK"

echo "== Assemblieren =="
python3 sw/asm.py sw/test_cpu.s -o sim/test_cpu
python3 sw/asm.py sw/demo.s -o sim/program

echo "== Kompilieren =="
ghdl -a --std=08 --workdir=$WORK \
    rtl/core/mips_pkg.vhd rtl/core/register_file.vhd rtl/core/alu.vhd \
    rtl/core/control_unit.vhd rtl/core/hazard_unit.vhd rtl/core/cp0.vhd \
    rtl/core/mips_cpu.vhd \
    rtl/soc/instr_mem.vhd rtl/soc/data_mem.vhd rtl/soc/uart.vhd \
    rtl/soc/gpio.vhd rtl/soc/timer_pwm.vhd rtl/soc/soc.vhd \
    rtl/top/top_arty_s7.vhd rtl/top/top_gatemate_a1.vhd \
    sim/tb_alu.vhd sim/tb_uart.vhd sim/tb_cpu.vhd sim/tb_soc.vhd sim/tb_dbg.vhd
echo "== Simulieren (aus sim/, damit die .mem-Dateien gefunden werden) =="
cd sim
for u in tb_alu tb_uart tb_cpu tb_soc; do
    ghdl -e --std=08 --workdir=work $u
done
FAIL=0
for t in tb_alu tb_uart tb_cpu tb_soc; do
    echo "--- $t ---"
    if ghdl -r --std=08 --workdir=work $t --max-stack-alloc=1048576; then
        echo "$t: PASS"
    else
        echo "$t: FAIL"
        FAIL=1
    fi
done
if [ $FAIL -eq 0 ]; then echo "ALLE TESTS BESTANDEN"; else echo "ES GAB FEHLER"; exit 1; fi
