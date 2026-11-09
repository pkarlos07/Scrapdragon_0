.section .text
.globl _start

_start:
    .rept 5000
        addi x1, x0, 4
        nop             # nops in between to prevent hazard
        nop
        nop
        nop
        nop
        addi x3, x1, 8
        nop
        nop
        nop
        nop
        nop
    .endr

    slti x0, x0, -256       # End simulation
    nop
    nop
    nop
    nop
    nop
