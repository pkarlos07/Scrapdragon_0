.section .text
.globl _start
_start:
    mul            x1, x0, x1
    nop             
    nop
    nop
    nop
    nop
    lui             x23, 8
    nop             # nops in between to prevent hazard
    nop
    nop
    nop
    nop
    mulhsu            x5, x2, x1
    nop             
    nop
    nop
    nop
    nop
    addi            x6, x0, 1
    nop             
    nop
    nop
    nop
    nop
    mulh           x28, x23, x5
    nop             # nops in between to prevent hazard
    nop
    nop
    nop
    nop
    slt             x11, x6, x5
    nop             # nops in between to prevent hazard
    nop
    nop
    nop
    nop
    slt             x12, x5, x5
    nop             # nops in between to prevent hazard
    nop
    nop
    nop
    nop
    slt             x10, x5, x6
    nop             # nops in between to prevent hazard
    nop
    nop
    nop
    nop
    sub x2, x1, x1
    nop
    nop
    nop
    nop
    nop
    addi x1, x0, 20
    nop
    nop
    nop
    nop
    nop
    lui x23, 8
    nop
    nop
    nop
    nop
    nop
    slti x0, x0, -256 # this is the magic instruction to end the simulation
    nop               # preventing fetching illegal instructions
    nop
    nop
    nop
    nop