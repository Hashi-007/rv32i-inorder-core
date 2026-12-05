    .option norvc
    .text
    .globl _start

_start:
    lui  x1, 0x1
    addi x2, x0, 42
    sw   x2, 0(x1)
    lw   x3, 0(x1)
    ebreak
