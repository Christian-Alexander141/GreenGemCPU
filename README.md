# GreenGemCPU

32-Bit MIPS-artiger Prozessor in VHDL — 5-Stufen-Pipeline, Harvard-Architektur,
minimale CP0-Einheit für Interrupts. Entwickelt als Steuerkern für eine
Schleifanlage (Ziel-FPGA: GateMate A1), lauffähig auch auf dem
Digilent Arty S7-50 als Entwicklungsboard.

## SoC-Übersicht

```
┌──────────────────────────────────────────────────────────────────────────┐
│                                 SOC                                      │
│  ┌────────────────────────────────────────────────────────────────────┐  │
│  │                         mips_cpu                                   │  │
│  │  ┌────┐ ┌────┐ ┌────┐ ┌────┐ ┌────┐                               │  │
│  │  │ IF │→│ ID │→│ EX │→│MEM │→│ WB │   Pipeline (kein Delay-Slot)    │  │
│  │  └──┬─┘ └─┬─┘ └─┬─┘ └────┘ └───┘                               │  │
│  │     │     │     │                                               │  │
│  │     │     │     ├──→ CP0 (Status/Cause/EPC)                    │  │
│  │     │     │     │    irq_take ← Timer-IRQ                    │  │
│  │     │     │     └──→ ALU + Hazard-Unit + Forwarding           │  │
│  │     │     │                                               │  │
│  │  imem_addr│    dmem_addr / dmem_we / dmem_be / dmem_data  │  │
│  │     │     └───────────────────────────────────────────────┘  │  │
│  └─────┼─────────────────────────────────────────────────────────┘  │
│        │                                                            │
│  ┌─────┴──────┐    ┌────────────────────────────────────────────┐  │
│  │ instr_mem  │    │              Datenbus / Adressdekodierung    │  │
│  │  (BRAM,    │    │  ┌─────────┐  ┌──────┐  ┌──────┐  ┌─────┐ │  │
│  │   synchron)│    │  │data_mem │  │ UART │  │ GPIO │  │Timer│ │  │
│  └────────────┘    │  │ 16 KiB  │  │0x10  │  │0x10  │  │/PWM │ │  │
│                    │  │  RAM    │  │000000│  │000010│  │0x10 │ │  │
│                    │  └─────────┘  └──────┘  └──────┘  │000020│ │  │
│                    │                                   └─────┘ │  │
│                    │  0x0000_0000                    IRQ-Status   │  │
│                    │  Reset 0x0 / IRQ 0x80         0x10000030    │  │
│                    └────────────────────────────────────────────┘  │
│                                                                    │
└────────────────────────────────────────────────────────────────────┘
         │                    │           │            │
      uart_txd/rxd        gpio_out/in   pwm_out    clk, rst
```

## Architektur

```
IF → ID → EX → MEM → WB
```

- **Branches** werden in EX aufgelöst (Flush von IF/ID + ID/EX)
- **j/jal und eret** werden in ID aufgelöst (Flush von IF/ID)
- **jr/jalr** werden in EX aufgelöst (Ziel = geforwardeter rs-Wert)
- **Load-Use-Hazard**: 1 Takt Stall (hazard_unit), Forwarding kombinatorisch
- **Kein Delay-Slot** — dokumentierte Abweichung zur klassischen MIPS-ISA
- **Interrupt**: wird in EX genommen (EPC = PC der Instruktion in EX),
  Vektor `0x00000080`, Rückkehr per `eret`

## ISA-Subset

| Kategorie | Befehle |
|---|---|
| Arithmetik/Logik | `add addu sub subu and or xor nor slt sltu` |
| Immediate | `addi addiu slti sltiu andi ori xori lui` |
| Shift | `sll srl sra sllv srlv srav` |
| Multiply/Divide | `mult multu div divu mfhi mflo mthi mtlo` |
| Branch | `beq bne blez bgtz bltz bgez` |
| Jump | `j jal jr jalr` |
| Load/Store | `lw lh lhu lb lbu sw sh sb` |
| Coprozessor 0 | `mfc0 mtc0 eret` |
| Pseudo | `li la move nop b` |

## CP0 (minimal)

| Register | Index | Bits | Bedeutung |
|---|---|---|---|
| Status | 12 | 0 = IE, 1 = EXL | Interrupt Enable / Exception Level |
| Cause | 13 | 8 = IP0 | Interrupt Pending |
| EPC | 14 | — | Exception-PC (Rücksprungadresse) |

Interrupt-Gating: `irq_take = irq AND valid AND NOT stall AND IE AND NOT EXL`

Ablauf: `mtc0 $t0, $12` (IE=1) → IRQ → `irq_take` setzt EXL=1, EPC, IP0=1,
Sprung nach `0x80` → Handler → `eret` löscht EXL, PC = EPC.
IP0 wird **nicht** von `eret` gelöscht — Quittierung per `mtc0` auf Cause
oder durch die IRQ-Quelle (Timer-Register `0x1000002C`).

## Speicherlandkarte (Datenbus)

| Adresse | Größe | Peripherie |
|---|---|---|
| `0x0000_0000 – 0x0000_3FFF` | 16 KiB | Daten-RAM |
| `0x1000_0000` | 16 B | UART DATA (R: RX-Byte, W: TX-Byte) |
| `0x1000_0004` | | UART STATUS (bit0 rx_valid, bit1 tx_busy) |
| `0x1000_0008` | | UART DIV (Takte pro Bit) |
| `0x1000_0010` | | GPIO OUT |
| `0x1000_0014` | | GPIO IN |
| `0x1000_0020` | 16 B | Timer CTRL (bit0 enable, bit1 irq_en) |
| `0x1000_0024` | | Timer PERIOD |
| `0x1000_0028` | | Timer DUTY |
| `0x1000_002C` | | Timer COUNT (R) / IRQ quittieren (W) |
| `0x1000_0030` | | IRQ STATUS (bit0 Timer-IRQ) |

Instruktionsspeicher separat (Harvard), Reset-Vektor `0x0`, IRQ-Vektor `0x80`.

## Projektstruktur

```
rtl/core/    Prozessorkern (mips_cpu, alu, control_unit, cp0, hazard_unit, ...)
rtl/soc/     SoC mit Speicher + MMIO-Peripherie (uart, gpio, timer_pwm)
rtl/top/     Board-Top-Level (top_arty_s7, top_gatemate_a1)
sim/         GHDL-Testbenches + assemblierte Testprogramme
sw/          Mini-Assembler (asm.py) + Test-/Demo-Programme
constraints/ XDC (Arty S7-50) / PCF (GateMate A1)
```

## Simulation (GHDL)

Voraussetzung: GHDL mit `--std=08` (VHDL-2008), Python 3.

```sh
sh sim/run_ghdl.sh
```

Das Skript assembliert die Testprogramme, kompiliert alle RTL-Dateien
und führt die Testbenches aus (`tb_alu`, `tb_uart`, `tb_cpu`, `tb_soc`).

Einzeln:

```sh
# Assemblieren
python3 sw/asm.py sw/test_cpu.s -o sim/test_cpu
python3 sw/asm.py sw/demo.s     -o sim/program

# Kompilieren + Ausführen (aus sim/)
cd sim
ghdl -a --std=08 ../rtl/core/*.vhd ../rtl/soc/*.vhd ../rtl/top/*.vhd tb_cpu.vhd
ghdl -e --std=08 tb_cpu
ghdl -r --std=08 tb_cpu --stop-time=200us

# CP0-Testbench
ghdl -a --std=08 ../rtl/core/mips_pkg.vhd ../rtl/core/cp0.vhd tb_cp0.vhd
ghdl -e --std=08 tb_cp0
ghdl -r --std=08 tb_cp0 --stop-time=1us
```

## Assembler

```sh
python3 sw/asm.py <input.s> [-o prefix]
```

Erzeugt `<prefix>.mem` (Instruktionen, hex pro Zeile, `$readmemh`-kompatibel),
`<prefix>_data.mem` (Daten) und `<prefix>.lst` (Listing).

Syntax: `.text` / `.data` Sektionen, `.org`, `.word`, `.asciiz`, Labels,
Register `$t0`–`$t9`, `$s0`–`$s7`, `$a0`–`$a3`, `$v0`–`$v1`, `$k0`–`$k1`,
`$sp`, `$ra`, `$zero` etc. Kommentare mit `#`.

## Board-Targets

| Board | Top-Level | Takt | Reset | Constraints |
|---|---|---|---|---|
| Digilent Arty S7-50 | `top_arty_s7` | 100 MHz (E3) | BTN0 (aktiv high) | `constraints/arty_s7_50.xdc` |
| GateMate A1 | `top_gatemate_a1` | 100 MHz Oszillator | aktiv low | `constraints/gatemate_a1.pcf` |

Arty S7-50 Pinning: LED0–3 = GPIO[3:0], SW0–3 → GPIO_IN[3:0],
PWM + GPIO[7:4] auf PMOD JA, USB-UART auf A9/D10.

## Demo-Programm

`sw/demo.s` zeigt: UART-Initialisierung und String-Ausgabe (115200 8N1 @ 100 MHz),
Timer/PWM mit periodischem Interrupt (1 s, 50 % Duty), Interrupt-Handler
mit `mtc0`/`eret`, UART-Echo mit LED-Toggle in der Hauptschleife.

## Dokumentation

Ausführliche Dokumentation als HTML in [`docu/`](docu/index.html):

| Datei | Inhalt |
|---|---|
| `docu/index.html` | Übersicht / Einstieg |
| `docu/01_dokumentation.html` | Ausführliche Anwenderdokumentation (Architektur, ISA, Assembler, Interrupts, MMIO, Simulation, FPGA) |
| `docu/02_datenblatt.html` | Pin-Belegung, Kennwerte, MMIO-Registerkarten, CP0, Interrupt-Verhalten |
| `docu/03_technische_beschreibung.html` | Implementierung: Pipeline, Hazards, Forwarding, Speicher, Synthese |
| `docu/04_formale_spezifikation.html` | Implementierungsunabhängige Architekturspezifikation (rebuild-fähig) |
