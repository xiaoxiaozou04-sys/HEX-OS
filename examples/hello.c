/* HEX-OS C 语言用户程序示例 - 直接写 PL011 UART */
volatile unsigned int *const UART_DR = (volatile unsigned int *)0x09000000;
volatile unsigned int *const UART_FR = (volatile unsigned int *)0x09000018;
static void putc(char c) {
    while (*UART_FR & 0x20) { }
    *UART_DR = (unsigned int)c;
}
void _start(void) {
    const char *s = "Hello from C on HEX-OS!\r\n";
    while (*s) putc(*s++);
    for (;;) { }
}
