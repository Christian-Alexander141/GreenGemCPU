#!/usr/bin/env python3
"""GreenGemCPU Mini-Assembler.

Usage: python3 asm.py <input.s> [-o prefix]
Erzeugt <prefix>.mem (Instruktionen, $readmemh-kompatibel, hex pro Zeile),
         <prefix>_data.mem (Daten) und <prefix>.lst (Listing).

Syntax:
  .text / .data   Sektionen (Adressraum ab 0)
  .word 0x..      Datenwort
  .asciiz "str"   String, little-endian gepackt, 0-terminiert
  label:          Marke
  beq $t0, $t1, label   Branch relativ (Wort-Offset)
  j / jal label        absolut (low 28 Bit)
  li $t0, 0x12345      Pseudo (addiu oder lui+ori)
  la $a0, marke        Pseudo (lui+ori, Datenadresse)
  nop, move, b        Pseudo
Register: $0..$31, $zero $at $v0 $v1 $a0-$a3 $t0-$t9 $s0-$s7 $k0 $k1 $gp $sp $fp $ra
Kommentare: #
"""
import sys
import re

REGS = {}
_names = ["zero","at","v0","v1","a0","a1","a2","a3",
          "t0","t1","t2","t3","t4","t5","t6","t7",
          "s0","s1","s2","s3","s4","s5","s6","s7",
          "t8","t9","k0","k1","gp","sp","fp","ra"]
for i, n in enumerate(_names):
    REGS["$" + n] = i
    REGS["$" + str(i)] = i
REGS["$s8"] = 30

def reg(tok):
    tok = tok.strip()
    if tok not in REGS:
        raise ValueError(f"unbekanntes Register: {tok}")
    return REGS[tok]

def imm(tok, labels=None):
    tok = tok.strip()
    if labels and tok in labels:
        return labels[tok]
    if tok.startswith("'") and tok.endswith("'"):
        return ord(tok[1])
    return int(tok, 0)

def enc_r(op, rs, rt, rd, sh, fn):
    return (op << 26) | (rs << 21) | (rt << 16) | (rd << 11) | (sh << 6) | fn

def enc_i(op, rs, rt, im):
    return (op << 26) | (rs << 21) | (rt << 16) | (im & 0xFFFF)

def enc_j(op, target):
    return (op << 26) | (target & 0x03FFFFFF)

R_FUNCS = {
    "sll": (0x00, "shift"), "srl": (0x02, "shift"), "sra": (0x03, "shift"),
    "sllv": (0x04, "shiftv"), "srlv": (0x06, "shiftv"), "srav": (0x07, "shiftv"),
    "jr": (0x08, "rs"), "jalr": (0x09, "jalr"),
    "mfhi": (0x10, "rd"), "mthi": (0x11, "rs"),
    "mflo": (0x12, "rd"), "mtlo": (0x13, "rs"),
    "mult": (0x18, "rr"), "multu": (0x19, "rr"), "div": (0x1A, "rr"), "divu": (0x1B, "rr"),
    "add": (0x20, "rrr"), "addu": (0x21, "rrr"), "sub": (0x22, "rrr"), "subu": (0x23, "rrr"),
    "and": (0x24, "rrr"), "or": (0x25, "rrr"), "xor": (0x26, "rrr"), "nor": (0x27, "rrr"),
    "slt": (0x2A, "rrr"), "sltu": (0x2B, "rrr"),
    "syscall": (0x0C, "none"),
}
I_OPS = {
    "addi": 0x08, "addiu": 0x09, "slti": 0x0A, "sltiu": 0x0B,
    "andi": 0x0C, "ori": 0x0D, "xori": 0x0E, "lui": 0x0F,
    "lb": 0x20, "lh": 0x21, "lw": 0x23, "lbu": 0x24, "lhu": 0x25,
    "sb": 0x28, "sh": 0x29, "sw": 0x2B,
    "beq": 0x04, "bne": 0x05, "blez": 0x06, "bgtz": 0x07,
}

def parse_memop(tok, labels=None):
    """'off($rs)' / '($rs)' / 'label' -> (off, rs)"""
    tok = tok.strip()
    m = re.match(r"^(-?\w*)\((\$\w+)\)$", tok)
    if m:
        off = int(m.group(1), 0) if m.group(1) else 0
        return off, reg(m.group(2))
    if labels and tok in labels:
        return labels[tok], 0
    try:
        return int(tok, 0), 0
    except ValueError:
        raise ValueError(f"Speicheroperand erwartet: {tok}")

def assemble(src):
    # Pass 1: Adressen
    text = []   # (lineno, mnemonic, args, addr)
    data = []   # (lineno, values)
    labels = {}
    section = ".text"
    taddr = 0
    daddr = 0
    lines = src.splitlines()
    parsed = []
    for ln, raw in enumerate(lines, 1):
        line = raw.split("#", 1)[0].strip()
        if not line:
            continue
        while True:
            m = re.match(r"^(\w+):\s*(.*)$", line)
            if not m:
                break
            labels[m.group(1)] = taddr if section == ".text" else daddr
            line = m.group(2).strip()
            if not line:
                break
        if not line:
            continue
        if line.startswith("."):
            parts = line.split(None, 1)
            directive = parts[0]
            arg = parts[1] if len(parts) > 1 else ""
            if directive == ".text":
                section = ".text"
            elif directive == ".data":
                section = ".data"
            elif directive == ".org":
                assert section == ".text", ".org nur in .text"
                taddr = int(arg, 0) & ~3
            elif directive in (".word", ".asciiz"):
                if section == ".text":
                    raise ValueError(f"{directive} nur in .data (Zeile {ln})")
                if directive == ".word":
                    vals = [imm(v) & 0xFFFFFFFF for v in arg.split(",")]
                    data.append((ln, vals))
                    daddr += 4 * len(vals)
                else:
                    s = arg.strip()
                    assert s.startswith('"') and s.endswith('"'), f"Zeile {ln}"
                    b = s[1:-1].encode("latin1").replace(b"\\r", b"\r").replace(b"\\n", b"\n").replace(b"\\t", b"\t") + b"\x00"
                    while len(b) % 4:
                        b += b"\x00"
                    vals = [int.from_bytes(b[i:i+4], "little") for i in range(0, len(b), 4)]
                    data.append((ln, vals))
                    daddr += 4 * len(vals)
            else:
                raise ValueError(f"unbekannte Direktive {directive} (Zeile {ln})")
        else:
            parts = line.split(None, 1)
            mn = parts[0]
            args = [a.strip() for a in parts[1].split(",")] if len(parts) > 1 else []
            if section == ".text":
                text.append((ln, mn, args, taddr))
                taddr += 8 if mn in ("li", "la") else 4  # li/la emittieren 2 Worte
            else:
                raise ValueError(f"Instruktion in .data (Zeile {ln})")
    return text, data, labels

def encode(text, data, labels):
    out = {}
    taddr_of = {}
    for ln, mn, args, addr in text:
        taddr_of[ln] = addr
        words = []
        m = mn
        a = args

        def branch_target(lbl):
            t = labels[lbl]
            off = (t - (addr + 4)) // 4
            assert -32768 <= off <= 32767, f"Branch zu weit (Zeile {ln})"
            return off

        if m in R_FUNCS:
            fn, form = R_FUNCS[m]
            if form == "shift":      # sll rd, rt, shamt
                words = [enc_r(0, 0, reg(a[1]), reg(a[0]), imm(a[2]) & 31, fn)]
            elif form == "rrr":      # op rd, rs, rt
                words = [enc_r(0, reg(a[1]), reg(a[2]), reg(a[0]), 0, fn)]
            elif form == "shiftv":   # sllv rd, rt, rs -> rs=Shamt-Quelle, rt=Wert
                words = [enc_r(0, reg(a[2]), reg(a[1]), reg(a[0]), 0, fn)]
            elif form == "rs":       # jr rs
                words = [enc_r(0, reg(a[0]), 0, 0, 0, fn)]
            elif form == "jalr":     # jalr rd, rs  (oder jalr rs -> rd=31)
                if len(a) == 1:
                    rd, rs = 31, reg(a[0])
                else:
                    rd, rs = reg(a[0]), reg(a[1])
                words = [enc_r(0, rs, 0, rd, 0, fn)]
            elif form == "rd":       # mfhi rd
                words = [enc_r(0, 0, 0, reg(a[0]), 0, fn)]
            elif form == "rr":       # mult rs, rt
                words = [enc_r(0, reg(a[0]), reg(a[1]), 0, 0, fn)]
            elif form == "none":
                words = [fn]
        elif m in I_OPS:
            op = I_OPS[m]
            if m == "lui":
                words = [enc_i(op, 0, reg(a[0]), imm(a[1]) & 0xFFFF)]
            elif m in ("beq", "bne"):
                words = [enc_i(op, reg(a[0]), reg(a[1]), branch_target(a[2]) & 0xFFFF)]
            elif m in ("blez", "bgtz"):
                words = [enc_i(op, reg(a[0]), 0, branch_target(a[1]) & 0xFFFF)]
            elif m in ("lw", "lh", "lhu", "lb", "lbu", "sw", "sh", "sb"):
                off, rs = parse_memop(a[1], labels)
                words = [enc_i(op, rs, reg(a[0]), off & 0xFFFF)]
            else:                    # addi rt, rs, imm ...
                words = [enc_i(op, reg(a[1]), reg(a[0]), imm(a[2]) & 0xFFFF)]
        elif m == "bltz" or m == "bgez":
            rt = 0 if m == "bltz" else 1
            words = [enc_i(0x01, reg(a[0]), rt, branch_target(a[1]) & 0xFFFF)]
        elif m == "j":
            words = [enc_j(0x02, labels[a[0]] >> 2)]
        elif m == "jal":
            words = [enc_j(0x03, labels[a[0]] >> 2)]
        elif m == "mfc0":
            words = [enc_r(0x10, 0x00, reg(a[0]), reg(a[1]), 0, 0)]
        elif m == "mtc0":
            words = [enc_r(0x10, 0x04, reg(a[0]), reg(a[1]), 0, 0)]
        elif m == "eret":
            words = [0x42000018]
        elif m == "nop":
            words = [0]
        elif m == "b":
            words = [enc_j(0x02, labels[a[0]] >> 2)]
        elif m == "move":
            words = [enc_r(0, reg(a[1]), 0, reg(a[0]), 0, 0x25)]  # or rd, rs, $zero
        elif m == "li":
            v = imm(a[1]) & 0xFFFFFFFF
            rt = reg(a[0])
            sv = v - 0x100000000 if v >= 0x80000000 else v
            if -32768 <= sv <= 32767:
                words = [enc_i(0x09, 0, rt, v & 0xFFFF)]
            else:
                words = [enc_i(0x0F, 0, rt, (v >> 16) & 0xFFFF),
                         enc_i(0x0D, rt, rt, v & 0xFFFF)]
        elif m == "la":
            v = labels[a[1]]
            rt = reg(a[0])
            words = [enc_i(0x0F, 0, rt, (v >> 16) & 0xFFFF),
                     enc_i(0x0D, rt, rt, v & 0xFFFF)]
        else:
            raise ValueError(f"unbekannte Instruktion {m} (Zeile {ln})")
        for w in words:
            out[addr] = w
            addr += 4
    return out

def main():
    inp = sys.argv[1]
    prefix = "program"
    if "-o" in sys.argv:
        prefix = sys.argv[sys.argv.index("-o") + 1]
    src = open(inp).read()
    text, data, labels = assemble(src)
    prog = encode(text, data, labels)

    maxaddr = max([a for _, _, _, a in text] + [0])
    with open(prefix + ".mem", "w") as f:
        for a in range(0, maxaddr + 4, 4):
            f.write(f"{prog.get(a, 0):08x}\n")

    dmax = 0
    dwords = {}
    for ln, vals in data:
        pass
    # Daten adresse rekonstruieren
    daddr = 0
    dmap = {}
    for ln, vals in data:
        for v in vals:
            dmap[daddr] = v
            daddr += 4
    with open(prefix + "_data.mem", "w") as f:
        for a in range(0, daddr, 4):
            f.write(f"{dmap.get(a, 0):08x}\n")

    with open(prefix + ".lst", "w") as f:
        for ln, mn, args, addr in text:
            w = prog.get(addr, 0)
            f.write(f"{addr:04x}: {w:08x}  {mn} {','.join(args)}\n")
    print(f"OK: {len(text)} Instruktionen, {daddr//4} Datenworte -> {prefix}.mem, {prefix}_data.mem, {prefix}.lst")

if __name__ == "__main__":
    main()
