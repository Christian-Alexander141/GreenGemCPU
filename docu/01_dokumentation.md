# GreenGemCPU — Dokumentation

**Version 1.0**

Ausführliche Dokumentation für Anwender und Integratoren des GreenGemCPU:
Was der Prozessor ist, wie er aufgebaut ist, wie man Programme schreibt
und wie man ihn auf einem FPGA-Board betreibt.

---

## 1. Was ist der GreenGemCPU?

Der GreenGemCPU ist ein 32-Bit-Prozessor in VHDL, der nach dem Vorbild der
klassischen MIPS-I-Architektur gebaut ist — mit einer wichtigen Vereinfachung:
**Es gibt keinen Branch-Delay-Slot.** Verzweigungen und Sprünge wirken sofort
auf die nächste Instruktion. Das vereinfacht Pipeline und Interrupt-Logik
erheblich, muss aber vom eigenen Assembler/Compiler berücksichtigt werden.

Der Prozessor ist als **Softcore für FPGAs** konzipiert und bildet zusammen mit
Speicher und Peripherie einen vollständigen **SoC** (System-on-Chip). Entwickelt
wurde er als Steuerkern für eine Schleifanlage (Ziel-FPGA: GateMate A1);
als Entwicklungsboard dient ein Digilent Arty S7-50.

### 1.1 Highlights

- 5-Stufen-Pipeline (IF/ID/EX/MEM/WB), taktsynchron
- Harvard-Architektur: getrennter Instruktions- und Datenbus
- Vollständiges Forwarding + Load-Use-Stall (1 Takt)
- Interrupt-System mit minimaler CP0-Einheit (Status/Cause/EPC)
- MMIO-Peripherie: UART (8N1), 32-Bit-GPIO, Timer/PWM mit IRQ
- Mini-Assembler in Python (keine externen Tools nötig außer GHDL)

## 2. Architektur im Überblick

```
┌──────────────────────────────────────────────────────────────┐
│  SOC                                                         │
│                                                              │
│  ┌──────────────────────────────────────────────────────┐    │
│  │  mips_cpu                                            │    │
│  │  ┌───┐ ┌───┐ ┌───┐ ┌────┐ ┌───┐                   │    │
│  │  │IF │→│ID │→│EX │→│MEM │→│WB │                   │    │
│  │  └──┬┘ └─┬─┘ └─┬─┘ └────┘ └───┘                   │    │
│  │     │    │     ├─ CP0 (Status/Cause/EPC)          │    │
│  │     │    │     ├─ ALU, Branch, Forwarding          │    │
│  │     │    │     └─ Hazard-Unit (Stall)             │    │
│  │  imem│    └────┴──── dmem ─────────────────────┐  │    │
│  └─────┼──────────────────────────────────────────┼──┘    │
│        │                                          │       │
│  ┌─────┴─────┐    ┌─────────────────────────────┘       │
│  │instr_mem  │    │  Datenbus: RAM + MMIO               │
│  │(BRAM 32KiB)│    │  UART / GPIO / Timer / IRQ-Status   │
│  └───────────┘    └─────────────────────────────────────┘
└──────────────────────────────────────────────────────────────┘
```

Die Pipeline-Stufen im Einzelnen:

| Stufe | Aufgabe |
|---|---|
| **IF** (Instruction Fetch) | PC berechnen, Instruktionsadresse an BRAM legen |
| **ID** (Decode) | Opcode dekodieren, Register lesen, Immediate erweitern, j/jal/eret auflösen |
| **EX** (Execute) | ALU-Operation, Branch-Vergleich, jr/jalr, mtc0/mfc0, Interrupt-Annahme |
| **MEM** (Memory) | Load/Store auf Datenbus, Byte-Enable, Ausrichtung |
| **WB** (Write Back) | Ergebnis in Registerdatei zurückschreiben |

Branches werden in **EX** entschieden, j/jal/eret in **ID** — jeweils mit
entsprechendem Flush der jüngeren Pipeline-Stufen.

## 3. Befehlssatz

Der GreenGemCPU implementiert ein MIPS-I-ähnliches Subset. Alle Instruktionen
sind 32 Bit breit. Die vollständigen Encodings und die formale Semantik sind in
`04_formale_spezifikation.md` beschrieben.

| Kategorie | Befehle |
|---|---|
| Arithmetik/Logik (R) | `add addu sub subu and or xor nor slt sltu` |
| Immediate (I) | `addi addiu slti sltiu andi ori xori lui` |
| Shifts | `sll srl sra sllv srlv srav` |
| Multiply/Divide | `mult multu div divu mfhi mflo mthi mtlo` |
| Branches | `beq bne blez bgtz bltz bgez` |
| Jumps | `j jal jr jalr` |
| Load/Store | `lw lh lhu lb lbu sw sh sb` |
| Coprozessor 0 | `mfc0 mtc0 eret` |
| Pseudo (Assembler) | `li la move nop b` |

**Wichtig:** Kein Delay-Slot. Die Instruktion nach einem Branch wird bei
genommenem Branch **nicht** ausgeführt.

## 4. Programmieren mit dem Mini-Assembler

### 4.1 Aufruf

```sh
python3 sw/asm.py <input.s> [-o prefix]
```

Ausgabe: `<prefix>.mem` (Instruktionen), `<prefix>_data.mem` (Daten),
`<prefix>.lst` (Listing).

### 4.2 Syntax

```asm
.text               # Instruktionssektion (Adresse ab 0)
    j   main        # Sprung

.org 0x80           # Interrupt-Vektor
irq_handler:
    mfc0 $k0, $14    # EPC lesen
    eret            # zurück zum unterbrochenen Programm

main:
    li   $t0, 0x10000020   # Pseudo: lui+ori bei großen Konstanten
    li   $t1, 1000
    sw   $t1, 4($t0)      # Timer-PERIOD = 1000
    li   $t0, 1
    mtc0 $t0, $12         # Status.IE = 1 (Interrupts freigeben)

loop:
    b    loop             # Endlosschleife

.data               # Datensektion
msg:  .asciiz "Hallo\r\n"
val:  .word 0x12345678
```

- Kommentare: `#` bis Zeilenende
- Register: `$0`–`$31` oder Namen (`$t0`, `$s0`, `$a0`, `$sp`, `$ra`, `$k0`, ...)
- Speicheroperanden: `offset($reg)`, `($reg)`, `label`
- Direktiven: `.text`, `.data`, `.org`, `.word`, `.asciiz`
- Pseudo-Befehle: `li` (1–2 Worte), `la`, `move`, `nop`, `b`

### 4.3 Beispiel: komplettes Demo-Programm

Siehe `sw/demo.s` — UART-Echo mit Timer-Interrupt und LED-Toggle.

## 5. Interrupt-Programmierung

### 5.1 CP0-Register

| Register | Index | Bits | Bedeutung |
|---|---|---|---|
| Status | 12 | [0]=IE, [1]=EXL | Interrupt Enable / Exception Level |
| Cause | 13 | [8]=IP0 | Interrupt Pending |
| EPC | 14 | [31:0] | Rücksprungadresse |

### 5.2 Ablauf

1. **Freigeben**: `li $t0, 1; mtc0 $t0, $12` (Status.IE = 1)
2. **IRQ passiert** (z.B. Timer): CPU sichert PC in EPC, setzt EXL=1 und
   IP0=1, springt nach `0x00000080`
3. **Handler** bei `0x80` ausführen (mit `.org 0x80` im Assembler)
4. **Quittieren**: Timer-IRQ durch Schreiben auf `0x1000002C` (COUNT),
   IP0 optional per `mtc0 $zero, $13` löschen
5. **Rückkehr**: `eret` → PC = EPC, EXL = 0

### 5.3 Handler-Skelett

```asm
.org 0x80
irq_handler:
    mfc0  $k0, $14          # EPC sichern (optional)
    sw    $k0, epc_save
    # ... IRQ-Quelle quittieren ...
    li    $k1, 0x1000002C   # Timer-COUNT: IRQ quittieren
    sw    $zero, 0($k1)
    eret
```

### 5.4 Wichtige Regeln

- Im Handler sind weitere Interrupts gesperrt (EXL=1), bis `eret` ausgeführt wird.
- `eret` löscht **nicht** IP0 — das muss separat quittiert werden.
- `$k0`/`$k1` sind für den Handler reserviert (werden nicht automatisch gesichert).

## 6. Peripherie (MMIO)

Alle Peripherie-Blöcke liegen ab `0x1000_0000` im Daten-Adressraum.
Zugriff per `lw`/`sw`. Details und Registerkarten: `02_datenblatt.md`.

| Block | Basis-Adresse | Funktion |
|---|---|---|
| UART | `0x1000_0000` | Serielle Schnittstelle (DATA/STATUS/DIV), 8N1 |
| GPIO | `0x1000_0010` | 32-Bit Ein-/Ausgänge |
| Timer/PWM | `0x1000_0020` | Zähler + PWM + periodischer IRQ |
| IRQ-Status | `0x1000_0030` | bit0 = Timer-IRQ pending |

### 6.1 UART-Senden (Polling)

```asm
    li   $t0, 0x10000004      # UART-STATUS
    li   $t1, 0x10000000      # UART-DATA
wait:
    lw   $t2, 0($t0)
    andi $t2, $t2, 2          # tx_busy?
    bne  $t2, $zero, wait
    li   $t3, 'A'
    sw   $t3, 0($t1)          # Zeichen senden
```

### 6.2 Timer-Interrupt einrichten

```asm
    li   $t0, 0x10000020      # Timer-Basis
    li   $t1, 100000000       # 1 s @ 100 MHz
    sw   $t1, 4($t0)          # PERIOD
    li   $t1, 50000000        # 50 % Duty
    sw   $t1, 8($t0)          # DUTY
    li   $t1, 3               # enable + irq_en
    sw   $t1, 0($t0)          # CTRL
    li   $t0, 1
    mtc0 $t0, $12             # global IE=1
```

## 7. Simulation und Tests

### 7.1 Voraussetzungen

- GHDL (mit `--std=08`, VHDL-2008)
- Python 3 (für den Assembler)

### 7.2 Alle Tests ausführen

```sh
sh sim/run_ghdl.sh
```

Das Skript assembliert `sw/test_cpu.s` und `sw/demo.s`, kompiliert alle
RTL-Dateien in ein Workdir und führt aus: `tb_alu`, `tb_uart`, `tb_cpu`,
`tb_soc`.

### 7.3 Einzelne Testbenches

```sh
cd sim
# CPU-Kompletttest (inkl. Interrupt-Test)
ghdl -a --std=08 ../rtl/core/*.vhd tb_cpu.vhd
ghdl -e --std=08 tb_cpu
ghdl -r --std=08 tb_cpu --stop-time=200us

# CP0-Einzeltests
ghdl -a --std=08 ../rtl/core/mips_pkg.vhd ../rtl/core/cp0.vhd tb_cp0.vhd
ghdl -e --std=08 tb_cp0
ghdl -r --std=08 tb_cp0 --stop-time=1us
```

### 7.4 Testprogramm (`sw/test_cpu.s`)

Testet: ALU-Operationen, Forwarding, Load-Use-Hazard, Store-Load-Hazard,
lui/ori/andi, Shifts, MULT/DIV, Branches, jal/jr, Byte/Halbwort-Zugriffe,
Interrupt (irq_cnt bei `0x200`, EPC bei `0x204`). Ergebnisse werden an
Datenadressen `0x100`–`0x204` geschrieben und vom Testbench geprüft.

## 8. FPGA-Integration

### 8.1 Arty S7-50 (Entwicklung)

Top-Level: `rtl/top/top_arty_s7.vhd`, Constraints: `constraints/arty_s7_50.xdc`.
100 MHz an E3, Reset = BTN0, LEDs/Switches/PMOD/UART siehe Datenblatt.

### 8.2 GateMate A1 (Zielplattform)

Top-Level: `rtl/top/top_gatemate_a1.vhd`, Constraints: `constraints/gatemate_a1.pcf`.
100 MHz Oszillator, Reset aktiv low, 8 LEDs, 32 GPIO out/in, UART, PWM.

### 8.3 Speicher initialisieren

Die `.mem`-Dateien (Instruktionen + Daten) werden beim Synthese-Build in die
BRAMs geladen (Generic `INIT_FILE` / `DATA_INIT` am SoC-Top). Für die Simulation
liegen sie im `sim/`-Verzeichnis.

## 9. Dateien im Überblick

```
doc/    Dokumentation (dieses Dokument, Datenblatt, techn. Beschreibung, formale Spezifikation)
rtl/    VHDL-Quellcode (core/, soc/, top/)
sim/    GHDL-Testbenches + .mem-Dateien + run_ghdl.sh
sw/     Mini-Assembler (asm.py) + Beispielprogramme
constraints/  XDC/PCF für beide Boards
```

## 10. Weitere Dokumente

| Dokument | Inhalt |
|---|---|
| `docu/02_datenblatt.md` | Pin-Belegung, MMIO-Register, elektrische Kennwerte |
| `docu/03_technische_beschreibung.md` | Pipeline, Hazards, Forwarding, Timing, Synthese |
| `docu/04_formale_spezifikation.md` | Vollständige ISA-Spezifikation (implementierungsunabhängig, rebuild-fähig) |
