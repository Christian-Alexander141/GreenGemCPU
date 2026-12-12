.text
    j   main
.org 0x80
    eret
main:
    li   $t0, 0x10000010
    sw   $t0, 0x100($zero)
    li   $t1, 0x12345678
    sw   $t1, 0x104($zero)
    li   $t2, 0x20000000
    li   $t3, 1
    sw   $t3, 0($t2)
end:
    j    end
