# GreenGemCPU Demo-Programm
# - Begruessung ueber UART (115200 8N1, 100 MHz Takt)
# - Timer/PWM: 1 s Periode, 50 % Duty, periodischer Interrupt
# - Interrupt-Handler zaehlt Ticks in 'tick' (Daten-RAM)
# - Hauptschleife: UART-Echo, LED0 toggelt bei jedem empfangenen Zeichen
#
# Assemblieren:  python3 sw/asm.py sw/demo.s -o sim/program
# (erzeugt sim/program.mem und sim/program_data.mem)

.text
    j   main

# ---- Interrupt-Vektor 0x80 ----
.org 0x80
irq_handler:
    lw    $k0, tick          # tick++
    addiu $k0, $k0, 1
    sw    $k0, tick
    li    $k1, 0x1000002C    # Timer-IRQ quittieren
    sw    $zero, 0($k1)
    eret

# ---- Hauptprogramm ----
main:
    li    $sp, 0x3FF0        # Stack an RAM-Ende

    la    $a0, msg
    jal   print
    la    $a0, msg2
    jal   print

    # GPIO: LED0 an
    li    $t0, 0x10000010
    li    $t1, 0x01
    sw    $t1, 0($t0)

    # Timer: Periode 1 s @100 MHz, Duty 50 %, IRQ enable
    li    $t0, 0x10000020
    li    $t1, 100000000
    sw    $t1, 4($t0)         # PERIOD
    li    $t1, 50000000
    sw    $t1, 8($t0)         # DUTY
    li    $t1, 3
    sw    $t1, 0($t0)         # CTRL: enable + irq_en

    # globaler Interrupt-Enable (CP0 Status.IE = 1)
    li    $t0, 1
    mtc0  $t0, $12

loop:
    li    $t0, 0x10000004    # UART-STATUS
    lw    $t1, 0($t0)
    andi  $t1, $t1, 1        # rx_valid?
    beq   $t1, $zero, loop
    li    $t0, 0x10000000    # UART-DATA
    lw    $t1, 0($t0)         # Zeichen lesen (loescht rx_valid)
    sw    $t1, 0($t0)         # Echo zurueck
    li    $t0, 0x10000010    # GPIO toggeln
    lw    $t1, 0($t0)
    xori  $t1, $t1, 1
    sw    $t1, 0($t0)
    j     loop

# ---- String ausgeben (a0 = Zeiger, 0-terminiert) ----
print:
    li    $t0, 0x10000004    # UART-STATUS
    li    $t1, 0x10000000    # UART-DATA
p_loop:
    lw    $t2, 0($t0)
    andi  $t2, $t2, 2        # tx_busy?
    bne   $t2, $zero, p_loop
    lb    $t3, 0($a0)
    beq   $t3, $zero, p_done
    sw    $t3, 0($t1)
    addiu $a0, $a0, 1
    j     p_loop
p_done:
    jr    $ra

.data
msg:  .asciiz "GreenGemCPU bereit\r\n"
msg2: .asciiz "UART-Echo + Timer-IRQ aktiv\r\n"
tick: .word 0
