/* HEX-OS 用户程序: 直接写 UART 打印, 不依赖 libc */
.section .text
.global _start
_start:
    ldr x0, =msg
    bl print
    /* 死循环 (等待中断) */
1:  wfe
    b 1b

/* print: x0 = 字符串指针, 直接写 PL011 UART */
print:
    ldr x1, =0x09000000   /* UART_DR */
    ldr x2, =0x09000018   /* UART_FR */
1:  ldrb w3, [x0], #1
    cbz w3, 2f
3:  ldr w4, [x2]
    and w4, w4, #0x20     /* TXFF bit5 */
    cbnz w4, 3b
    str w3, [x1]
    b 1b
2:  ret

.section .rodata
msg: .asciz "Hello from HEX-OS user program!\n"
