# GreenGemCPU — Datenblatt

**32-Bit MIPS-artiger Prozessor-SoC in VHDL**
Version 1.0

---

## 1. Allgemeine Daten

| Merkmal | Wert |
|---|---|
| Typ | Harvard-Prozessor-SoC (FPGA weichkern) |
| Wortbreite | 32 Bit |
| Register | 32 × 32 Bit + HI/LO |
| Instruktionsspeicher | 32 KiB BRAM (8192 Worte, konfigurierbar) |
| Datenspeicher | 16 KiB BRAM (4096 Worte, konfigurierbar) |
| Takt | bis 100 MHz (getestet), board-abhängig |
| Reset | synchron, aktiv high |
| Betriebsspannung | board-abhängig (FPGA-I/O) |
| Beschreibungssprache | VHDL-2008 |

## 2. Pin-Belegung

### 2.1 SoC-Top (`soc`)

| Pin | Richtung | Breite | Beschreibung |
|---|---|---|---|
| `clk` | in | 1 | Systemtakt |
| `rst` | in | 1 | Reset, aktiv high, synchron |
| `uart_txd` | out | 1 | UART TX (FPGA → PC) |
| `uart_rxd` | in | 1 | UART RX (PC → FPGA) |
| `gpio_out` | out | 32 | GPIO-Ausgangsregister |
| `gpio_in` | in | 32 | GPIO-Eingänge |
| `pwm_out` | out | 1 | Timer-PWM-Ausgang |
| `pc_debug` | out | 32 | aktuelle PC (Debug) |
| `dbg_uart_state` | out | 2 | UART-TX-Zustand (Debug) |
| `dbg_uart_cnt` | out | 32 | UART-TX-Bitzähler (Debug) |
| `dbg_uart_div` | out | 32 | UART-DIV-Register (Debug) |

### 2.2 Board-Top Arty S7-50 (`top_arty_s7`)

| Pin | FPGA-Pin | Richtung | Funktion |
|---|---|---|---|
| `clk100` | E3 | in | 100 MHz |
| `btn[0]` | D9 | in | Reset (aktiv high) |
| `btn[3:1]` | C9, B9, B8 | in | — |
| `sw[3:0]` | A8, C11, C10, A10 | in | → GPIO_IN[3:0] |
| `led[3:0]` | H5, J5, T9, T10 | out | ← GPIO_OUT[3:0] |
| `ja[3:0]` | J17, J18, K1, K2 | out | ← GPIO_OUT[7:4] |
| `pwm` | J17 | out | PWM |
| `uart_txd` | D10 | out | USB-UART TX |
| `uart_rxd` | A9 | in | USB-UART RX |

### 2.3 Board-Top GateMate A1 (`top_gatemate_a1`)

| Pin | Richtung | Funktion |
|---|---|---|
| `clk` | in | 100 MHz Oszillator |
| `rst_n` | in | Reset, aktiv low |
| `leds[7:0]` | out | ← GPIO_OUT[7:0] |
| `gpio[31:0]` | out | ← GPIO_OUT (Anlage: Schrittmotoren etc.) |
| `gpio_in[31:0]` | in | → GPIO_IN (Endschalter, Drehgeber) |
| `uart_txd` | out | USB-UART TX |
| `uart_rxd` | in | USB-UART RX |
| `pwm` | out | Spindel-/Vorschub-PWM |

## 3. Elektrische Kennwerte

| Parameter | Wert | Bemerkung |
|---|---|---|
| Systemtakt | 100 MHz (nominal) | board-abhängig, bis 100 MHz getestet |
| UART-Baudrate | 115200 (Default) | über DIV-Register programmierbar |
| UART-Format | 8N1 | fest |
| UART-Takte pro Bit (Default) | CLK_FREQ / BAUD = 868 @ 100 MHz / 115200 | |
| Timer-Auflösung | 1 Takt (10 ns @ 100 MHz) | |
| PWM-Frequenz | CLK_FREQ / (PERIOD+1) | PERIOD ist 32 Bit |
| Reset-Polarität | aktiv high (synchron) | |

## 4. Speicherlandkarte

### 4.1 Übersicht

```
0x0000_0000 ┌──────────────────────┐
            │   Daten-RAM (16 KiB)  │  LW/SW/LB/SB...
0x0000_3FFF └──────────────────────┘
0x0000_4000     (undef. — liest 0)
   ...
0x1000_0000 ┌──────────────────────┐
            │   UART   (16 B)        │
0x1000_000F └──────────────────────┘
0x1000_0010 ┌──────────────────────┐
            │   GPIO   (16 B)        │
0x1000_001F └──────────────────────┘
0x1000_0020 ┌──────────────────────┐
            │   Timer/PWM (16 B)     │
0x1000_002F └──────────────────────┘
0x1000_0030 ┌──────────────────────┐
            │   IRQ-Status (16 B)    │
0x1000_003F └──────────────────────┘
```

### 4.2 UART-Register (Basis `0x1000_0000`)

| Offset | Name | R/W | Bits | Beschreibung |
|---|---|---|---|---|
| `+0x0` | DATA | R/W | [7:0] | W: TX-Byte; R: RX-Byte (löscht rx_valid) |
| `+0x4` | STATUS | R | [0]=rx_valid, [1]=tx_busy | |
| `+0x8` | DIV | R/W | [31:0] | Takte pro Bit |

### 4.3 GPIO-Register (Basis `0x1000_0010`)

| Offset | Name | R/W | Bits | Beschreibung |
|---|---|---|---|---|
| `+0x0` | OUT | R/W | [31:0] | Ausgangs-Pins |
| `+0x4` | IN | R | [31:0] | Eingangs-Pins |

### 4.4 Timer/PWM-Register (Basis `0x1000_0020`)

| Offset | Name | R/W | Bits | Beschreibung |
|---|---|---|---|---|
| `+0x0` | CTRL | R/W | [0]=enable, [1]=irq_en | |
| `+0x4` | PERIOD | R/W | [31:0] | Periode in Takten (Default `0x0000FFFF`) |
| `+0x8` | DUTY | R/W | [31:0] | PWM-High-Zeit (Default `0x00008000`) |
| `+0xC` | COUNT | R/W | [31:0] | R: Zähler; W: IRQ quittieren + Reset |

### 4.5 IRQ-Status (Basis `0x1000_0030`)

| Offset | Bit | Beschreibung |
|---|---|---|
| `+0x0` | [0] | Timer-IRQ pending |

## 5. CP0-Register (CPU-intern)

| Index | Name | Bits | Beschreibung |
|---|---|---|---|
| 12 | Status | [0]=IE, [1]=EXL | Interrupt Enable / Exception Level |
| 13 | Cause | [8]=IP0 | Interrupt Pending |
| 14 | EPC | [31:0] | Exception-PC |

Zugriff: `mfc0 rt, $rd` / `mtc0 rt, $rd` / `eret`.

## 6. Interrupt-Verhalten

| Parameter | Wert |
|---|---|
| IRQ-Eingang | `irq` (level-aktiv), Quelle: Timer |
| Annahme-Bedingung | `irq AND IE AND NOT EXL` |
| IRQ-Vektor | `0x00000080` |
| Reset-Vektor | `0x00000000` |
| EPC bei Annahme | PC der unterbrochenen Instruktion |
| Rückkehr | `eret` → PC = EPC, EXL = 0 |
| IP0-Quittierung | mtc0 auf Cause oder Timer-COUNT (0x1000002C) |
| Verschachtelung | nein (EXL sperrt weitere IRQs bis eret) |

## 7. Befehlssatz (Kurzreferenz)

| Gruppe | Befehle |
|---|---|
| Arith./Logik | `add addu sub subu and or xor nor slt sltu` |
| Immediate | `addi addiu slti sltiu andi ori xori lui` |
| Shift | `sll srl sra sllv srlv srav` |
| Mult/Div | `mult multu div divu mfhi mflo mthi mtlo` |
| Branch | `beq bne blez bgtz bltz bgez` |
| Jump | `j jal jr jalr` |
| Load/Store | `lw lh lhu lb lbu sw sh sb` |
| CP0 | `mfc0 mtc0 eret` |

Details und Encodings: `docu/04_formale_spezifikation.md`.
