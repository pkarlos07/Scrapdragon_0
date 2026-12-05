.section .text
.globl _start

_start:
    addi x1, x0, 8
    .rept 5000
        addi x2, x1, 1
        mul  x3, x1, x1
        div  x4, x1, x1
    .endr

    slti x0, x0, -256       # End simulation    
