# GreenGemCPU — Technische Beschreibung

**Version 1.0** — beschreibt die tatsächliche Implementierung (VHDL/RTL) des
GreenGemCPU: Pipeline-Struktur, Hazard-Behandlung, Timing, Speicheranbindung
und Synthese-Hinweise. Die architekturale (implementierungsunabhängige) Sicht
findet sich in `04_formale_spezifikation.md`.

---

## 1. Pipeline-Übersicht

5 Stufen, alle Pipeline-Register taktsynchron (steigende Flanke):

```
IF ──► ID ──► EX ──► MEM ──► WB
```

| Stufe | Funktion |
|---|---|
| **IF** | PC-Generierung (`next_pc`), Instruktionsspeicher-Adressausgabe |
| **ID** | Dekodierung (control_unit), Register-Read, Immediate-Extension, j/jal/eret-Entscheidung |
| **EX** | ALU, Branch-Entscheidung, jr/jalr, CP0-mtc0/mfc0, Interrupt-Annahme |
| **MEM** | Datenspeicher-Zugriff (Load/Store), Byte-Enable, Load-Ausrichtung |
| **WB** | Rückschreiben in Registerdatei |

### 1.1 PC-Logik (`next_pc`)

Priorität (höchste zuerst):

```
rst          → RESET_VECTOR (0x00000000)
stall        → PC halten
irq_take     → IRQ_VECTOR (0x00000080)
branch_taken → branch_target
jr_taken     → fwd_a (geforwardeter rs-Wert)
id_jump      → jump_target (aus ID)
id_eret      → EPC
sonst        → PC + 4
```

Der Instruktionsspeicher ist ein synchroner BRAM-Leseport: `imem_addr = next_pc`,
das Ergebnis steht eine Taktperiode später in IF/ID.

### 1.2 Flush-Verhalten

- **Branch/jr in EX**: IF/ID und ID/EX werden zu Bubbles (`CTRL_NOP`).
- **j/jal/eret in ID**: IF/ID wird zur Bubble.
- **irq_take in EX**: IF/ID und ID/EX werden zu Bubbles.
- **stall**: PC und IF/ID halten, ID/EX wird zur Bubble.

## 2. Hazard-Behandlung

### 2.1 Load-Use-Hazard (1 Takt Stall)

Eine Load-Instruktion in EX liefert ihr Ergebnis erst in MEM. Abhängige
Instruktionen in ID (alle, die rs oder rt in EX lesen — inkl. Branches und
jr/jalr) müssen einen Takt pausieren:

```
stall = (id_ex.mem_read AND (id_ex.rt = id.rs OR id_ex.rt = id.rt))
```

### 2.2 Store-Load-Hazard (1 Takt Stall)

Ein Store in MEM schreibt erst am Ende von MEM. Ein Load in EX derselben
Adresse würde den alten Wert lesen:

```
stall |= (id_ex_load AND ex_mem_store AND ex_mem_addr = ex_addr)
```

### 2.3 Forwarding (kombinatorisch, in EX)

Datenabhängigkeiten ohne Load werden durch Forwarding gelöst:

- **EX/MEM → EX**: `ex_mem_fwd_val` (ALU-Ergebnis, Load-Daten oder PC+4 der
  Instruktion in MEM) wird an ALU-Eingang A oder B weitergeleitet, wenn
  `ex_mem_write_reg = id_ex.rs` bzw. `id_ex.rt`.
- **MEM/WB → EX**: `wb_result` wird weitergeleitet, wenn `mem_wb_write_reg`
  passt.
- Priorität: EX/MEM-Forward hat Vorrang vor MEM/WB-Forward.

### 2.4 Registerdatei: Write-on-Falling-Edge

Die Registerdatei schreibt auf der **fallenden** Taktflanke. Dadurch kann WB
in der ersten Zylus-Hälfte schreiben und ID in der zweiten Hälfte lesen — auch
Distanz-3-Abhängigkeiten (z.B. `jal` → `jr $ra`) benötigen keinen zusätzlichen
Stall.

## 3. ALU

Kombinatorisches 32-Bit-Ergebnis. HI/LO-Register werden **getaktet** (steigende
Flanke) bei `mult/multu/div/divu/mthi/mtlo` aktualisiert. `div` mit Divisor 0
liefert 0 (LO) bzw. lässt HI/LO unverändert.

## 4. CP0 (siehe auch formale Spezifikation §6)

Drei Register: Status (12), Cause (13), EPC (14). kombinatorisches Lesen über
`rd_index`. Schreibzugriff im Taktprozess mit Priorität (letzte Zuweisung gewinnt):

1. `mtc0` (falls aktiv)
2. `irq_take` oder `eret` (überschreibt mtc0 bei Gleichzeitigkeit)

## 5. Speicher

### 5.1 Instruktionsspeicher (`instr_mem`)

- BRAM, synchroner Leseport (1 Takt Latenz).
- Größe über Generic `DEPTH` (Default 8192 Worte = 32 KiB).
- Initialisierung über `.mem`-Datei (hex, ein Wort pro Zeile).
- Adressauflösung: `mem[addr[31:2] mod DEPTH]`.

### 5.2 Datenspeicher (`data_mem`)

- BRAM, dual-port: Port A lesen (synchron), Port B schreiben (synchron, mit Byte-Enable).
- Wortorganisiert, 4 Byte pro Wort, little-endian.
- Größe über Generic `DEPTH` (Default 4096 Worte = 16 KiB).
- RAM wird selektiert, wenn `addr[31:14] = 0` (also `0x0000_0000`–`0x0000_3FFF`).

### 5.3 MMIO-Anbindung

- MMIO-Adressen haben `addr[31:28] = 0x1`. Dekodierung über `addr[31:4]`:
  - `0x1000000` → UART, `0x1000001` → GPIO, `0x1000002` → Timer, `0x1000003` → IRQ-Status.
- **Lesen**: Peripherie-Rdata ist kombinatorisch aus der EX-Adresse; der Wert wird
  am Takt in `mmio_latch` übernommen und im MEM-Zyklus an die CPU gegeben.
- **Schreiben**: Adresse aus MEM (`dmem_wr_addr`), Byte-Enable wird nicht auf MMIO
  angewendet (immer komplettes Wort).

## 6. Timer/PWM

- 32-Bit-Zähler, läuft wenn `CTRL.bit0 = 1`.
- Umlauf bei `count = PERIOD`: `count ← 0`, `irq_flag ← 1`.
- `irq = irq_flag AND CTRL.bit1` (level-aktiv).
- PWM: `pwm = (count < DUTY)`.
- Schreiben auf COUNT (Offset `0xC`): quittiert IRQ und setzt Zähler zurück.
- Defaults nach Reset: PERIOD = `0x0000FFFF`, DUTY = `0x00008000`.

## 7. UART

- 8N1, LSB zuerst, programmierbarer Bit-Takt (`DIV`, Default = CLK_FREQ/BAUD).
- TX: 4-Zustandsautomat (IDLE/START/DATA/STOP), ein Byte gleichzeitig.
- RX: Flankenerkennung auf Startbit, Sampling in Bitmitte, 2-stufiger Synchronizer.
- `rx_valid` wird durch Lesen von DATA (Offset 0) gelöscht.
- Schreiben auf DATA bei busyem TX wird ignoriert.

## 8. Top-Level / Board-Anbindung

### 8.1 Arty S7-50 (`top_arty_s7`)

| Signal | Pin | Richtung | Funktion |
|---|---|---|---|
| `clk100` | E3 | in | 100 MHz Systemtakt |
| `btn[0]` | D9 | in | Reset (aktiv high) |
| `btn[3:1]` | C9, B9, B8 | in | unbenutzt |
| `sw[3:0]` | A8, C11, C10, A10 | in | → GPIO_IN[3:0] |
| `led[3:0]` | H5, J5, T9, T10 | out | ← GPIO_OUT[3:0] |
| `ja[3:0]` | J17, J18, K1, K2 | out | ← GPIO_OUT[7:4] (PMOD JA) |
| `pwm` | J17 | out | Timer-PWM |
| `uart_txd` | D10 | out | FPGA → PC |
| `uart_rxd` | A9 | in | PC → FPGA |

### 8.2 GateMate A1 (`top_gatemate_a1`)

| Signal | Richtung | Funktion |
|---|---|---|
| `clk` | in | 100 MHz Oszillator |
| `rst_n` | in | Reset, aktiv low |
| `leds[7:0]` | out | ← GPIO_OUT[7:0] |
| `gpio[31:0]` | out | ← GPIO_OUT (Schrittmotoren etc.) |
| `gpio_in[31:0]` | in | → GPIO_IN (Endschalter etc.) |
| `uart_txd` / `uart_rxd` | out / in | USB-UART |
| `pwm` | out | Spindel-/Vorschub-PWM |

Pinning siehe `constraints/gatemate_a1.pcf`.

## 9. Synthese-Hinweise

- VHDL-2008 (`--std=08`) erforderlich (numeric_std-`sra` auf signed).
- BRAM-Initialisierung über `impure function` in Signal-Deklaration — von
  GHDL (Simulation) und gängigen Synthese-Tools (Xilinx Vivado, Gatemate) unterstützt.
- Speichergrößen über Generics konfigurierbar (`INSTR_DEPTH`, `DATA_DEPTH`).
- Geschätzter Ressourcenbedarf (Arty S7-50, 8192/4096 Worte): ca. 2–3 BRAM36,
  wenige hundert LUTs/FFs (ohne Peripherie ca. 1 BRAM + ALU/Registerfile).
- Keine kombinatorischen Schleifen; alle Zustände taktsynchron.

## 10. Simulation / Verifikation

```sh
sh sim/run_ghdl.sh          # assembliert + führt alle Testbenches aus
```

Testbenches: `tb_alu`, `tb_uart`, `tb_cpu` (inkl. Interrupt-Test), `tb_soc`,
`tb_cp0` (dedizierte CP0-Tests: Reset, mtc0/mfc0, irq_take, eret, Priorität).
