# GreenGemCPU — Formale Spezifikation

**Version 1.0** — Diese Spezifikation beschreibt die Architektur des GreenGemCPU
vollständig und implementierungsunabhängig. Ein Prozessor, der dieser
Spezifikation genügt, ist funktional äquivalent zum GreenGemCPU, unabhängig
von interner Struktur (Pipeline, Speicherorganisation, RTL-Details).

---

## 1. Grundlegende Eigenschaften

| Merkmal | Wert |
|---|---|
| Architektur | 32-Bit, little-endian, Harvard (getrennter Instruktions-/Datenbus) |
| Register | 32 × 32 Bit Universalregister `$0`–`$31`; `$0` ist fest 0 |
| Adressraum | 32 Bit, byte-adressierbar, Wort-alignment bei LW/SW |
| Instruktionslänge | fest 32 Bit, alle Instruktionen wort-aligned |
| Delay-Slot | **keiner** — Branches/Jumps wirken sofort auf die nächste Instruktion |
| Endianness | Little-Endian (Byte 0 = niederwertigstes Byte) |
| Reset-Verhalten | PC = `0x00000000`, alle Register = 0, CP0-Status/Cause/EPC = 0 |

## 2. Instruktionsformate

Alle Instruktionen sind 32 Bit breit. Bit 31 ist das MSB.

### 2.1 R-Typ (Register-Register)

```
 31      26 25    21 20    16 15    11 10     6 5      0
┌──────────┬─────────┬─────────┬─────────┬────────┬────────┐
│ opcode   │   rs    │   rt    │   rd    │ shamt  │ funct  │
│  6 Bit   │  5 Bit  │  5 Bit  │  5 Bit  │ 5 Bit  │ 6 Bit  │
└──────────┴─────────┴─────────┴─────────┴────────┴────────┘
```

### 2.2 I-Typ (Immediate)

```
 31      26 25    21 20    16 15              0
┌──────────┬─────────┬─────────┬─────────────────┐
│ opcode   │   rs    │   rt    │    immediate    │
│  6 Bit   │  5 Bit  │  5 Bit  │     16 Bit      │
└──────────┴─────────┴─────────┴─────────────────┘
```

### 2.3 J-Typ (Jump)

```
 31      26 25                          0
┌──────────┬────────────────────────────┐
│ opcode   │          target            │
│  6 Bit   │         26 Bit             │
└──────────┴────────────────────────────┘
```

Sprungziel = `{PC+4}[31:28] & target & "00"` (low 28 Bit des Wortes).

## 3. Befehlssatz (ISA)

### 3.1 Opcodes

| Opcode | Name | Format | Beschreibung |
|---|---|---|---|
| `000000` | R-Typ | R | siehe funct-Tabelle |
| `000001` | REGIMM | I | `bltz` (rt=0), `bgez` (rt=1) |
| `000010` | `j` | J | Sprung zu target |
| `000011` | `jal` | J | Sprung + Link: `$31 ← PC+4` |
| `000100` | `beq` | I | Branch wenn `rs = rt` |
| `000101` | `bne` | I | Branch wenn `rs ≠ rt` |
| `000110` | `blez` | I | Branch wenn `rs ≤ 0` (signed) |
| `000111` | `bgtz` | I | Branch wenn `rs > 0` (signed) |
| `001000` | `addi` | I | `rt ← rs + imm` (signed, Überlauf ignoriert) |
| `001001` | `addiu` | I | `rt ← rs + imm` (unsigned, kein Überlauf) |
| `001010` | `slti` | I | `rt ← (rs < imm signed) ? 1 : 0` |
| `001011` | `sltiu` | I | `rt ← (rs < imm unsigned) ? 1 : 0` |
| `001100` | `andi` | I | `rt ← rs AND zero_ext(imm)` |
| `001101` | `ori` | I | `rt ← rs OR zero_ext(imm)` |
| `001110` | `xori` | I | `rt ← rs XOR zero_ext(imm)` |
| `001111` | `lui` | I | `rt ← imm << 16` |
| `010000` | COP0 | R | `mfc0` / `mtc0` / `eret` (siehe §6) |
| `100000` | `lb` | I | `rt ← sign_ext(Mem[rs+imm].byte)` |
| `100001` | `lh` | I | `rt ← sign_ext(Mem[rs+imm].half)` |
| `100011` | `lw` | I | `rt ← Mem[rs+imm]` (Wort) |
| `100100` | `lbu` | I | `rt ← zero_ext(Mem[rs+imm].byte)` |
| `100101` | `lhu` | I | `rt ← zero_ext(Mem[rs+imm].half)` |
| `101000` | `sb` | I | `Mem[rs+imm].byte ← rt[7:0]` |
| `101001` | `sh` | I | `Mem[rs+imm].half ← rt[15:0]` |
| `101011` | `sw` | I | `Mem[rs+imm] ← rt` (Wort) |

### 3.2 R-Typ-Funktionen (funct-Feld)

| funct | Name | Beschreibung |
|---|---|---|
| `000000` | `sll` | `rd ← rt << shamt` |
| `000010` | `srl` | `rd ← rt >> shamt` (logisch) |
| `000011` | `sra` | `rd ← rt >> shamt` (arithmetisch) |
| `000100` | `sllv` | `rd ← rt << rs[4:0]` |
| `000110` | `srlv` | `rd ← rt >> rs[4:0]` (logisch) |
| `000111` | `srav` | `rd ← rt >> rs[4:0]` (arithmetisch) |
| `001000` | `jr` | `PC ← rs` |
| `001001` | `jalr` | `rd ← PC+4; PC ← rs` |
| `001100` | `syscall` | keine Wirkung (reserviert) |
| `010000` | `mfhi` | `rd ← HI` |
| `010001` | `mthi` | `HI ← rs` |
| `010010` | `mflo` | `rd ← LO` |
| `010011` | `mtlo` | `LO ← rs` |
| `011000` | `mult` | `{HI,LO} ← rs × rt` (signed, 64 Bit) |
| `011001` | `multu` | `{HI,LO} ← rs × rt` (unsigned, 64 Bit) |
| `011010` | `div` | `LO ← rs / rt, HI ← rs mod rt` (signed) |
| `011011` | `divu` | `LO ← rs / rt, HI ← rs mod rt` (unsigned) |
| `100000` | `add` | `rd ← rs + rt` |
| `100001` | `addu` | `rd ← rs + rt` |
| `100010` | `sub` | `rd ← rs − rt` |
| `100011` | `subu` | `rd ← rs − rt` |
| `100100` | `and` | `rd ← rs AND rt` |
| `100101` | `or` | `rd ← rs OR rt` |
| `100110` | `xor` | `rd ← rs XOR rt` |
| `100111` | `nor` | `rd ← NOT (rs OR rt)` |
| `101010` | `slt` | `rd ← (rs < rt signed) ? 1 : 0` |
| `101011` | `sltu` | `rd ← (rs < rt unsigned) ? 1 : 0` |

### 3.3 Immediate-Sign-Extension

- `addi`, `addiu`, `slti`, `sltiu`, Loads/Stores: Immediate wird **sign-extended** auf 32 Bit.
- `andi`, `ori`, `xori`, `lui`: Immediate wird **zero-extended** auf 32 Bit.

### 3.4 Branch-Ziel

Branch-Ziel = `PC + 4 + sign_ext(imm) << 2` (relativ zum Delay-Slot-less PC+4,
d.h. die nächste Instruktion nach dem Branch).

### 3.5 Semantik von Branches/Jumps (kein Delay-Slot)

Die auf einen Branch/Jump folgende Instruktion wird **nicht** ausgeführt, wenn der
Branch genommen wird. Es gibt keine Delay-Slot-Instruktion.

## 4. Register

| Nr. | Name | Verwendung |
|---|---|---|
| `$0` | `$zero` | konstant 0 (Schreibzugriffe werden ignoriert) |
| `$1` | `$at` | Assembler-reserviert |
| `$2`–`$3` | `$v0`–`$v1` | Rückgabewerte |
| `$4`–`$7` | `$a0`–`$a3` | Argumente |
| `$8`–`$15` | `$t0`–`$t7` | temporär |
| `$16`–`$23` | `$s0`–`$s7` | gesichert |
| `$24`–`$25` | `$t8`–`$t9` | temporär |
| `$26`–`$27` | `$k0`–`$k1` | Kernel/Interrupt-Handler |
| `$28` | `$gp` | globaler Zeiger |
| `$29` | `$sp` | Stack-Pointer |
| `$30` | `$fp`/`$s8` | Frame-Pointer |
| `$31` | `$ra` | Rücksprungadresse |

Spezielle Register: **HI**, **LO** (32 Bit, nur über `mfhi/mflo/mthi/mtlo` zugänglich).

## 5. Speichermodell

### 5.1 Adressraum (Datenbus)

| Bereich | Größe | Funktion |
|---|---|---|
| `0x0000_0000` – `0x0000_3FFF` | 16 KiB | Daten-RAM (Lese-/Schreibzugriff) |
| `0x1000_0000` – `0x1000_000F` | 16 B | UART (MMIO) |
| `0x1000_0010` – `0x1000_001F` | 16 B | GPIO (MMIO) |
| `0x1000_0020` – `0x1000_002F` | 16 B | Timer/PWM (MMIO) |
| `0x1000_0030` – `0x1000_003F` | 16 B | IRQ-Status (MMIO) |

Adressen außerhalb dieser Bereiche: Lesezugriff liefert 0, Schreibzugriff wird ignoriert.

### 5.2 Instruktionsspeicher (Harvard)

Getrennter Instruktionsbus. Der Instruktionsspeicher ist mindestens 8192 Worte (32 KiB).
Reset-Vektor: `0x00000000`. IRQ-Vektor: `0x00000080`.

### 5.3 Ausrichtung und Byte-Enable

- `lw`/`sw`: Adresse muss wort-aligned sein (Bit 1:0 = 0). Verhalten bei Fehlausrichtung ist undefiniert.
- `lh`/`lhu`/`sh`: Adresse muss halfword-aligned sein (Bit 0 = 0).
- `lb`/`lbu`/`sb`: beliebige Byte-Adresse.
- Little-Endian: Byte an Adresse `A` ist `Mem[A/4][(A mod 4)*8+7 : (A mod 4)*8]`.

### 5.4 MMIO-Register

#### UART (`0x1000_0000`)

| Offset | Name | R/W | Beschreibung |
|---|---|---|---|
| `0x0` | DATA | R/W | W: TX-Byte senden (falls TX frei); R: RX-Byte (löscht rx_valid) |
| `0x4` | STATUS | R | bit0 = rx_valid, bit1 = tx_busy |
| `0x8` | DIV | R/W | Takte pro Bit (Default = CLK_FREQ/BAUD) |

Format: 8N1, LSB zuerst.

#### GPIO (`0x1000_0010`)

| Offset | Name | R/W | Beschreibung |
|---|---|---|---|
| `0x0` | OUT | R/W | Ausgangsregister (32 Bit, direkt auf Pins) |
| `0x4` | IN | R | Eingangs-Pins (32 Bit, read-only) |

#### Timer/PWM (`0x1000_0020`)

| Offset | Name | R/W | Beschreibung |
|---|---|---|---|
| `0x0` | CTRL | R/W | bit0 = enable, bit1 = irq_enable |
| `0x4` | PERIOD | R/W | Periode in Takten (Umlauf bei count = PERIOD) |
| `0x8` | DUTY | R/W | PWM-High-Zeit in Takten |
| `0xC` | COUNT | R/W | R: Zählerstand; W: IRQ quittieren + Zähler zurücksetzen |

PWM-Ausgang: `pwm = '1'` solange `count < DUTY`. IRQ (level) bei jedem Umlauf,
wenn `irq_enable = 1`.

#### IRQ-Status (`0x1000_0030`)

| Offset | Bit | Beschreibung |
|---|---|---|
| `0x0` | 0 | Timer-IRQ pending |

## 6. Coprozessor 0 (CP0) — Interrupt-Modell

### 6.1 CP0-Register

| Index (rd) | Name | Beschreibung |
|---|---|---|
| 12 (`01100`) | Status | bit0 = IE, bit1 = EXL |
| 13 (`01101`) | Cause | bit8 = IP0 |
| 14 (`01110`) | EPC | Exception-PC |

### 6.2 Status-Bits

| Bit | Name | Bedeutung |
|---|---|---|
| 0 | IE | Interrupt Enable — globale Freigabe |
| 1 | EXL | Exception Level — gesetzt bei Interrupt-Annahme, löscht IE-Wirkung |

### 6.3 Cause-Bits

| Bit | Name | Bedeutung |
|---|---|---|
| 8 | IP0 | Interrupt Pending — gesetzt bei Interrupt-Annahme |

### 6.4 Instruktionen

| Instruktion | Encoding | Semantik |
|---|---|---|
| `mfc0 rt, rd` | `COP0, rs=00000, rt, rd, funct=0` | `rt ← CP0[rd]` |
| `mtc0 rt, rd` | `COP0, rs=00100, rt, rd, funct=0` | `CP0[rd] ← rt` |
| `eret` | `0x42000018` | `PC ← EPC; EXL ← 0` (IP0 bleibt unverändert) |

### 6.5 Interrupt-Ablauf (architektural)

Ein externer Interrupt-Eingang `irq` (level-aktiv) wird angenommen, wenn gilt:

```
irq_take = irq AND IE AND NOT EXL
```

Bei Annahme:
1. `EPC ← PC` der aktuell ausgeführten Instruktion (die den Interrupt verzögert hat)
2. `Cause.IP0 ← 1`
3. `Status.EXL ← 1`
4. `PC ← 0x00000080` (IRQ-Vektor)
5. Die Instruktion, die im Pipeline-Stadium war, wird nicht zu Ende geführt;
   alle jüngeren Instruktionen werden verworfen.

`eret` kehrt zurück: `PC ← EPC`, `EXL ← 0`. **IP0 wird durch `eret nicht gelöscht** —
die Quittierung erfolgt durch Schreiben auf Cause (mtc0) oder die IRQ-Quelle.

### 6.6 Priorität

Wenn in demselben Takt ein Interrupt angenommen wird und ein `mtc0` write läuft,
hat der Interrupt Vorrang (EPC/EXL/IP0 vom Interrupt gewinnen).

## 7. Reset

- `rst = 1` (synchron, aktiv high): PC ← `0x00000000`, alle GPRs ← 0, HI/LO ← 0,
  CP0 Status/Cause/EPC ← 0, MMIO-Register auf Default (UART-DIV = CLK_FREQ/BAUD,
  Timer-PERIOD = `0x0000FFFF`, Timer-DUTY = `0x00008000`, GPIO-OUT = 0).

## 8. Undefiniertes Verhalten

- Fehlausgerichtete `lw`/`sw`/`lh`/`lhu`/`sh`
- `div`/`divu` mit Divisor 0 (Ergebnis undefiniert)
- Lesen/Schreiben auf undekodierte CP0-Register (Rückgabe 0, Schreibzugriff ignoriert)
- Schreiben auf `$zero` (wird ignoriert)
