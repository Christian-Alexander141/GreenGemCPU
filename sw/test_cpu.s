# GreenGemCPU CPU-Testprogramm (wird von sim/tb_cpu.vhd geladen)
# Schreibt Ergebnisse an Datenadressen 0x100.. und beendet sich ueber
# "tohost" (Schreibzugriff auf 0x20000000). irq_cnt/epc liegen bei 0x200/0x204.
# Der Testbench pulsed irq, sobald das Programm in der wait1-Schleife ist.

.text
    j   main

.org 0x80
irq_handler:
    lw    $k0, 0x200          # irq_cnt++
    addiu $k0, $k0, 1
    sw    $k0, 0x200
    mfc0  $k1, $14            # EPC sichern
    sw    $k1, 0x204
    eret

main:
    # 1) ALU + Forwarding
    addiu $t0, $zero, 5
    addiu $t1, $zero, 7
    add   $t2, $t0, $t1       # 12
    sw    $t2, 0x100($zero)
    sub   $t3, $t1, $t0       # 2
    sw    $t3, 0x104($zero)
    and   $t4, $t0, $t1       # 5
    or    $t5, $t0, $t1       # 7
    xor   $t6, $t0, $t1       # 2
    nor   $t7, $t0, $zero     # ~5
    sw    $t4, 0x108($zero)
    sw    $t5, 0x10c($zero)
    sw    $t6, 0x110($zero)
    sw    $t7, 0x114($zero)
    slt   $s0, $t0, $t1       # 1
    sltu  $s1, $t1, $t0       # 0
    sw    $s0, 0x118($zero)
    sw    $s1, 0x11c($zero)

    # 2) Load-Use-Hazard (Stall noetig)
    lw    $t0, 0x100($zero)   # 12
    addiu $t1, $t0, 1         # 13
    sw    $t1, 0x120($zero)

    # 3) Store-Load gleiche Adresse (Stall noetig)
    addiu $t0, $zero, 55
    sw    $t0, 0x124($zero)
    lw    $t1, 0x124($zero)   # 55
    sw    $t1, 0x128($zero)

    # 4) lui/ori/andi
    lui   $t0, 0x1234
    ori   $t0, $t0, 0x5678
    sw    $t0, 0x12c($zero)   # 0x12345678
    andi  $t1, $t0, 0xFF00
    sw    $t1, 0x130($zero)   # 0x5600

    # 5) Shifts
    addiu $t0, $zero, 1
    sll   $t1, $t0, 4         # 16
    srl   $t2, $t1, 2         # 4
    addiu $t4, $zero, -8
    sra   $t5, $t4, 1         # -4
    addiu $t6, $zero, 4
    sllv  $t7, $t0, $t6       # 16
    srlv  $s2, $t1, $t2       # 16 >> 4 = 1
    srav  $s3, $t4, $t0       # -8 >> 1 = -4
    sw    $t1, 0x134($zero)
    sw    $t2, 0x138($zero)
    sw    $t5, 0x13c($zero)
    sw    $t7, 0x140($zero)
    sw    $s2, 0x144($zero)
    sw    $s3, 0x148($zero)

    # 6) MULT/DIV + HI/LO
    addiu $t0, $zero, 6
    addiu $t1, $zero, 7
    mult  $t0, $t1
    mflo  $t2                 # 42
    mfhi  $t3                 # 0
    sw    $t2, 0x14c($zero)
    sw    $t3, 0x150($zero)
    addiu $t0, $zero, 100
    addiu $t1, $zero, 7
    div   $t0, $t1
    mflo  $t2                 # 14
    mfhi  $t3                 # 2
    sw    $t2, 0x154($zero)
    sw    $t3, 0x158($zero)
    addiu $t0, $zero, -1
    multu $t0, $t0            # 0xFFFFFFFF^2 = 0xFFFFFFFE_00000001
    mflo  $t2                 # 1
    mfhi  $t3                 # 0xFFFFFFFE
    sw    $t2, 0x15c($zero)
    sw    $t3, 0x160($zero)

    # 7) Branches
    addiu $t0, $zero, 3
    beq   $t0, $zero, fail1  # nicht genommen
    bne   $t0, $zero, br1     # genommen
fail1:
    addiu $t2, $zero, 99
    sw    $t2, 0x164($zero)
br1:
    addiu $t2, $zero, 1
    sw    $t2, 0x164($zero)   # 1
    blez  $zero, br2          # 0 <= 0: genommen
    j     fail2
br2:
    addiu $t0, $zero, -5
    bgtz  $t0, fail2          # nicht genommen
    bltz  $t0, br3            # genommen
fail2:
    addiu $t2, $zero, 99
    sw    $t2, 0x168($zero)
br3:
    bgez  $zero, br4          # 0 >= 0: genommen
    j     fail3
br4:
    addiu $t2, $zero, 2
    sw    $t2, 0x168($zero)   # 2
    addiu $t0, $zero, 5
    blez  $t0, fail3          # 5 > 0: nicht genommen
    bgtz  $t0, br5            # genommen
fail3:
    addiu $t2, $zero, 99
    sw    $t2, 0x16c($zero)
br5:
    addiu $t2, $zero, 3
    sw    $t2, 0x16c($zero)   # 3

    # 8) jal/jr
    jal   func
    sw    $v0, 0x170($zero)  # 77

    # 9) Byte/Halbworte (Bereich 0x180, damit sw-Terme nicht kollidieren)
    addiu $t0, $zero, 0x80    # als Byte -128
    sb    $t0, 0x180($zero)
    lb    $t1, 0x180($zero)    # 0xFFFFFF80
    lbu   $t2, 0x180($zero)    # 0x00000080
    sw    $t1, 0x184($zero)
    sw    $t2, 0x188($zero)
    lui   $t0, 0x1234
    ori   $t0, $t0, 0x8001
    sh    $t0, 0x18c($zero)    # low half = 0x8001
    lh    $t1, 0x18c($zero)    # 0xFFFF8001
    lhu   $t2, 0x18c($zero)    # 0x00008001
    sw    $t1, 0x190($zero)
    sw    $t2, 0x194($zero)

    # 10) Interrupt-Test: IE setzen, warten; TB pulsed irq.
    # Handler erhoeht irq_cnt -> Schleife wird verlassen.
    li    $t0, 1
    mtc0  $t0, $12
wait1:
    lw    $t0, 0x200($zero)
    beq   $t0, $zero, wait1
after_irq:
    lw    $t0, 0x200($zero)   # irq_cnt
    sw    $t0, 0x1a0($zero)

    # 11) tohost -> TB beendet die Simulation
    li    $t0, 0x20000000
    li    $t1, 1
    sw    $t1, 0($t0)
end:
    j     end

func:
    addiu $v0, $zero, 77
    jr    $ra
