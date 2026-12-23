/* HEX-OS 链接脚本 — QEMU virt 加载地址 0x40080000 */
ENTRY(_start)
SECTIONS
{
    . = 0x40080000;
    .text : { *(.text.boot) *(.text) }
    .rodata : { *(.rodata) }
    .data : { *(.data) }
    .bss : {
        __bss_start = .;
        *(.bss)
        *(COMMON)
        __bss_end = .;
    }
    . = ALIGN(16);
    _stack_top = . + 0x4000;  /* 16KB 栈 */
}
