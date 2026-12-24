/* ============================================================
 * HEX-OS 2.0 微内核 — 纯 aarch64 汇编 (非 Linux, 非 C)
 * QEMU virt 平台, PL011 UART @ 0x09000000
 * 汇编 -> 纯十六进制机器码 (.bin)
 * ============================================================ */

.section .text.boot
.global _start
_start:
    /* 设置栈指针 */
    ldr x1, =_stack_top
    mov sp, x1
    /* 清 BSS */
    ldr x0, =__bss_start
    ldr x1, =__bss_end
1:  str xzr, [x0], #8
    cmp x0, x1
    b.lo 1b
    /* 初始化物理页分配器 (mem_next = __bss_end 对齐到 4KB) */
    ldr x0, =__bss_end
    add x0, x0, #0xFFF
    and x0, x0, #0xFFFFFFFFFFFFF000
    ldr x1, =mem_next
    str x0, [x1]
    /* 进入主程序 */
    bl uart_init
    bl boot_log
    bl irq_init
    bl virtio_init
    bl blk_init
    bl banner
    bl shell

halt:
    wfe
    b halt

/* ============ 中断处理 (GIC + generic timer) ============ */
.section .text
.align 11
vector_table:
    /* 当前 EL, SP_EL0 */
    b sync_handler
    .align 7
    b irq_handler
    .align 7
    b sync_handler
    .align 7
    b sync_handler
    .align 7
    /* 当前 EL, SP_ELx */
    b sync_handler
    .align 7
    b irq_handler
    .align 7
    b sync_handler
    .align 7
    b sync_handler
    .align 7
    /* 低 EL, AArch64 */
    b sync_handler
    .align 7
    b irq_handler
    .align 7
    b sync_handler
    .align 7
    b sync_handler
    .align 7
    /* 低 EL, AArch32 */
    b sync_handler
    .align 7
    b irq_handler
    .align 7
    b sync_handler
    .align 7
    b sync_handler
    .align 7

/* 同步异常: 打印 ESR 后死循环 */
sync_handler:
    ldr x0, =str_sync
    bl uart_puts
    mrs x0, esr_el1
    bl print_hex8
    ldr x0, =str_far
    bl uart_puts
    mrs x0, far_el1
    bl print_hex8
    ldr x0, =str_nl
    bl uart_puts
1:  wfe
    b 1b

/* IRQ handler: 处理定时器中断 */
irq_handler:
    sub sp, sp, #256
    stp x0, x1, [sp, #0]
    stp x2, x3, [sp, #16]
    stp x4, x5, [sp, #32]
    stp x6, x7, [sp, #48]
    stp x8, x9, [sp, #64]
    stp x10, x11, [sp, #80]
    stp x12, x13, [sp, #96]
    stp x14, x15, [sp, #112]
    stp x16, x17, [sp, #128]
    stp x18, x19, [sp, #144]
    stp x20, x21, [sp, #160]
    stp x22, x23, [sp, #176]
    stp x24, x25, [sp, #192]
    stp x26, x27, [sp, #208]
    stp x28, x29, [sp, #224]
    str x30, [sp, #240]
    /* 读 GICC_IAR 确认中断 */
    ldr x0, =0x0801000C
    ldr w1, [x0]
    /* 检查 timer 中断 (30) */
    cmp w1, #30
    b.ne 2f
    /* timer tick: 递增计数器 (不打印, 避免干扰输出) */
    ldr x3, =tick_count
    ldr x4, [x3]
    add x4, x4, #1
    str x4, [x3]
    /* 重置 timer (0.1 秒 @ 62.5MHz = 6250000) */
    ldr x2, =6250000
    msr cntp_tval_el0, x2
2:  /* 写 GICC_EOIR 结束中断 */
    ldr x0, =0x08010010
    str w1, [x0]
    /* 恢复上下文 */
    ldp x0, x1, [sp, #0]
    ldp x2, x3, [sp, #16]
    ldp x4, x5, [sp, #32]
    ldp x6, x7, [sp, #48]
    ldp x8, x9, [sp, #64]
    ldp x10, x11, [sp, #80]
    ldp x12, x13, [sp, #96]
    ldp x14, x15, [sp, #112]
    ldp x16, x17, [sp, #128]
    ldp x18, x19, [sp, #144]
    ldp x20, x21, [sp, #160]
    ldp x22, x23, [sp, #176]
    ldp x24, x25, [sp, #192]
    ldp x26, x27, [sp, #208]
    ldp x28, x29, [sp, #224]
    ldr x30, [sp, #240]
    add sp, sp, #256
    eret

/* irq_init: 设置向量表 + GIC + 定时器 + 使能 IRQ */
irq_init:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    /* 设置 VBAR_EL1 */
    ldr x0, =vector_table
    msr vbar_el1, x0
    /* GIC 初始化 */
    bl gic_init
    /* 定时器初始化 */
    bl timer_init
    /* 使能 IRQ (清 DAIF 的 I bit) */
    msr daifclr, #2
    ldr x0, =str_irq_ok
    bl uart_puts
    ldp x29, x30, [sp], #16
    ret

/* gic_init: 使能 GIC + timer 中断 (PPI 30) */
gic_init:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    /* GICD_CTLR = 1 (enable distributor) */
    ldr x0, =0x08000000
    mov w1, #1
    str w1, [x0, #0x000]
    /* GICC_CTLR = 1 (enable CPU interface) */
    ldr x0, =0x08010000
    mov w1, #1
    str w1, [x0, #0x000]
    /* GICC_PMR = 0xFF (所有优先级) */
    mov w1, #0xFF
    str w1, [x0, #0x004]
    /* 使能中断 30 (timer) */
    ldr x0, =0x08000000
    mov w1, #1
    lsl w1, w1, #30
    str w1, [x0, #0x100]          /* GICD_ISENABLER[0] */
    /* 中断 30 目标 CPU 0 */
    mov w1, #1
    strb w1, [x0, #0x800 + 30]    /* GICD_ITARGETSR[30] */
    ldp x29, x30, [sp], #16
    ret

/* timer_init: 设置 generic timer */
timer_init:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    /* 定时器值 0.1 秒 (62.5MHz * 0.1 = 6250000) */
    ldr x0, =6250000
    msr cntp_tval_el0, x0
    /* 使能定时器 */
    mov x0, #1
    msr cntp_ctl_el0, x0
    ldp x29, x30, [sp], #16
    ret

/* ============ 内存管理 (物理页分配器) ============ */
/* page_alloc: x0 = 页数 (每页 4KB), 返回 x0 = 地址 (4KB 对齐) */
page_alloc:
    ldr x1, =mem_next
    ldr x2, [x1]                  /* 当前分配指针 */
    lsl x3, x0, #12               /* 字节数 = 页数 * 4096 */
    add x4, x2, x3                /* 新指针 */
    str x4, [x1]                  /* 更新 */
    mov x0, x2                    /* 返回地址 */
    ret

/* page_free_count: 返回剩余可分配页数到 x0 */
page_free_count:
    ldr x0, =mem_next
    ldr x1, [x0]                  /* 当前指针 */
    ldr x2, =0x50000000           /* RAM 结束 (256MB) */
    sub x0, x2, x1
    lsr x0, x0, #12               /* 页数 */
    ret

/* ============ MMU 页表 (1GB 段 identity mapping) ============ */
/* mmu_init: 设置页表 + 使能 MMU (identity mapping) */
mmu_init:
    stp x29, x30, [sp, #-32]!
    stp x19, x20, [sp, #16]
    mov x29, sp
    /* 分配 Level 0 (PGD) 和 Level 1 (PUD) 页表 */
    mov x0, #1
    bl page_alloc
    mov x19, x0                    /* Level 0 */
    mov x0, #1
    bl page_alloc
    mov x20, x0                    /* Level 1 */
    /* Level 0[0] = Level 1 地址 + table 标志 (0b11) */
    mov x1, x20
    orr x1, x1, #3
    str x1, [x19, #0]
    /* Level 1[0] = 0x00000000 (1GB, device memory, 覆盖 MMIO) */
    mov x1, #0
    orr x1, x1, #0b01              /* block */
    mov x2, #1
    lsl x2, x2, #10
    orr x1, x1, x2                 /* AF = 1 */
    mov x2, #1
    lsl x2, x2, #2
    orr x1, x1, x2                 /* AttrIndx = 1 (device) */
    str x1, [x20, #0]
    /* Level 1[1] = 0x40000000 (1GB, normal memory, 覆盖 RAM) */
    mov x1, #0x40000000
    orr x1, x1, #0b01              /* block */
    mov x2, #1
    lsl x2, x2, #10
    orr x1, x1, x2                 /* AF = 1 */
    mov x2, #3
    lsl x2, x2, #8
    orr x1, x1, x2                 /* SH = inner shareable */
    str x1, [x20, #8]
    /* 设置 TTBR0_EL1 */
    msr ttbr0_el1, x19
    /* 设置 TCR_EL1: T0SZ=16(48位VA), TG0=4KB, SH0=inner, ORGN0/IRGN0=WB-WA */
    mov x1, #16                    /* T0SZ */
    mov x2, #3
    lsl x2, x2, #12
    orr x1, x1, x2                 /* SH0 = 3 */
    mov x2, #1
    lsl x2, x2, #10
    orr x1, x1, x2                 /* ORGN0 = 1 */
    mov x2, #1
    lsl x2, x2, #8
    orr x1, x1, x2                 /* IRGN0 = 1 */
    msr tcr_el1, x1
    /* 设置 MAIR_EL1: attr0=normal(0xFF), attr1=device(0x04) */
    mov x1, #0xFF
    mov x2, #0x04
    lsl x2, x2, #8
    orr x1, x1, x2
    msr mair_el1, x1
    /* 使能 MMU (SCTLR_EL1.M = 1) */
    mrs x1, sctlr_el1
    orr x1, x1, #1
    msr sctlr_el1, x1
    isb
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

/* ============ virtio-blk 驱动 ============ */
/* blk_init: 扫描 virtio MMIO 找 blk (id=2), 初始化 */
blk_init:
    stp x29, x30, [sp, #-48]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x29, sp
    /* 扫描找 device id = 2 (blk) */
    ldr x20, =0x0a000000
    mov w21, #0
1:  cmp w21, #32
    b.ge 9f
    ldr w0, [x20]
    ldr w1, =0x74726976
    cmp w0, w1
    b.ne 8f
    ldr w0, [x20, #8]
    cmp w0, #2
    b.ne 8f
    b 10f
8:  add x20, x20, #0x200
    add w21, w21, #1
    b 1b
9:  ldr x0, =str_noblk
    bl uart_puts
    b 99f
10: /* 保存 base + legacy 初始化 */
    ldr x1, =blk_base
    str x20, [x1]
    mov w1, #0
    str w1, [x20, #0x070]          /* reset */
    mov w1, #1
    str w1, [x20, #0x070]          /* ACK */
    mov w1, #0
    str w1, [x20, #0x014]
    ldr w2, [x20, #0x010]          /* features */
    mov w1, #0
    str w1, [x20, #0x024]
    str w2, [x20, #0x020]          /* guest features */
    mov w1, #3
    str w1, [x20, #0x070]          /* DRIVER */
    mov w1, #4096
    str w1, [x20, #0x028]          /* GuestPageSize */
    mov w1, #0
    str w1, [x20, #0x030]          /* QueueSel = 0 */
    mov w1, #16
    str w1, [x20, #0x038]          /* QueueNum = 16 */
    mov w1, #4096
    str w1, [x20, #0x03c]          /* QueueAlign */
    ldr x2, =blk_desc
    lsr x2, x2, #12
    str w2, [x20, #0x040]          /* QueuePFN */
    /* 重置计数器 (必须在 DRIVER_OK 之前, 设备才能读到正确的 avail.idx) */
    ldr x0, =blk_avail_idx
    strh wzr, [x0]
    ldr x0, =blk_last_used
    strh wzr, [x0]
    ldr x0, =blk_avail
    strh wzr, [x0, #2]             /* avail.idx = 0 */
    ldr x0, =blk_used
    strh wzr, [x0, #2]             /* used.idx = 0 */
    mov w1, #7
    str w1, [x20, #0x070]          /* DRIVER_OK */
    ldr x0, =str_blk_ok
    bl uart_puts
99: ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

/* blk_read: x0 = 扇区号, 读 512 字节到 blk_buf+16, 返回 status(0=OK) */
blk_read:
    stp x29, x30, [sp, #-32]!
    stp x19, x20, [sp, #16]
    mov x29, sp
    msr daifset, #2                /* 屏蔽 IRQ, 避免中断干扰轮询 */
    mov x20, x0                    /* 扇区号 */
    ldr x19, =blk_buf
    /* header: type=0(read), reserved=0, sector */
    str wzr, [x19, #0]
    str wzr, [x19, #4]
    str x20, [x19, #8]
    /* descriptor 链: header(16,R) -> data(512,W) -> status(1,W) */
    ldr x0, =blk_desc
    mov x1, x19
    str x1, [x0, #0]               /* desc0 addr */
    mov w2, #16
    str w2, [x0, #8]               /* len */
    mov w2, #0x01
    strh w2, [x0, #12]             /* NEXT */
    mov w2, #1
    strh w2, [x0, #14]             /* next=1 */
    add x1, x19, #16
    str x1, [x0, #16]              /* desc1 addr (data) */
    mov w2, #512
    str w2, [x0, #24]              /* len */
    mov w2, #0x03
    strh w2, [x0, #28]             /* NEXT|WRITE */
    mov w2, #2
    strh w2, [x0, #30]             /* next=2 */
    add x1, x19, #16+512
    str x1, [x0, #32]              /* desc2 addr (status) */
    mov w2, #1
    str w2, [x0, #40]              /* len */
    mov w2, #0x02
    strh w2, [x0, #44]             /* WRITE */
    strh wzr, [x0, #46]            /* next */
    /* available ring: idx 递增 */
    ldr x0, =blk_avail_idx
    ldrh w2, [x0]
    add w3, w2, #1
    strh w3, [x0]
    and w4, w2, #0xF
    ldr x0, =blk_avail
    add x0, x0, #4
    lsl x5, x4, #1
    strh wzr, [x0, x5]             /* ring[idx] = 0 */
    ldr x0, =blk_avail
    strh w3, [x0, #2]              /* avail.idx = 新 idx */
    /* 内存屏障: 确保 descriptor/available 对设备可见 */
    dsb sy
    /* notify */
    ldr x0, =blk_base
    ldr x0, [x0]
    mov w1, #0
    str w1, [x0, #0x050]
    /* 轮询 used ring: used idx > last_used */
    ldr x0, =blk_used
    ldr x2, =blk_last_used
    ldrh w3, [x2]                  /* last_used */
    ldr x1, =1000000
1:  ldrh w5, [x0, #2]              /* used idx -> w5 (不能碰 w2, w2=x2 是 last_used 指针) */
    cmp w5, w3
    b.ne 2f                        /* 有新结果 */
    /* 忙等延时 */
    mov w6, #0
5:  add w6, w6, #1
    cmp w6, #2000
    b.lt 5b
    sub x1, x1, #1
    cbnz x1, 1b
    mov w0, #0xFF                  /* 超时 */
    b 3f
2:  strh w5, [x2]                  /* 更新 last_used = used.idx */
    ldrb w0, [x19, #16+512]       /* status */
3:  msr daifclr, #2                /* 恢复 IRQ */
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

/* blk_write: x0=扇区号, x1=数据指针(512字节), 返回 status(0=OK) */
blk_write:
    stp x29, x30, [sp, #-32]!
    stp x19, x20, [sp, #16]
    mov x29, sp
    msr daifset, #2                /* 屏蔽 IRQ */
    mov x20, x0                    /* 扇区号 */
    mov x19, x1                    /* 数据指针 */
    /* header: type=1(write), reserved=0, sector */
    ldr x0, =blk_buf
    mov w2, #1
    str w2, [x0, #0]               /* type = 1 (write) */
    str wzr, [x0, #4]              /* reserved */
    str x20, [x0, #8]              /* sector */
    /* 复制数据 512 字节到 blk_buf+16 */
    ldr x0, =blk_buf
    add x0, x0, #16
    mov w2, #0
1:  ldrb w3, [x19, w2, sxtw]
    strb w3, [x0, w2, sxtw]
    add w2, w2, #1
    cmp w2, #512
    b.lt 1b
    /* descriptor 链: header(16,R) -> data(512,R) -> status(1,W) */
    ldr x0, =blk_desc
    ldr x1, =blk_buf
    str x1, [x0, #0]               /* desc0 addr (header) */
    mov w2, #16
    str w2, [x0, #8]
    mov w2, #0x01
    strh w2, [x0, #12]             /* NEXT */
    mov w2, #1
    strh w2, [x0, #14]             /* next=1 */
    ldr x1, =blk_buf
    add x1, x1, #16
    str x1, [x0, #16]              /* desc1 addr (data) */
    mov w2, #512
    str w2, [x0, #24]
    mov w2, #0x01
    strh w2, [x0, #28]             /* NEXT (device 读, 无 WRITE) */
    mov w2, #2
    strh w2, [x0, #30]             /* next=2 */
    ldr x1, =blk_buf
    add x1, x1, #16+512
    str x1, [x0, #32]              /* desc2 addr (status) */
    mov w2, #1
    str w2, [x0, #40]
    mov w2, #0x02
    strh w2, [x0, #44]             /* WRITE */
    strh wzr, [x0, #46]
    /* available ring: idx 递增 */
    ldr x0, =blk_avail_idx
    ldrh w2, [x0]
    add w3, w2, #1
    strh w3, [x0]
    and w4, w2, #0xF
    ldr x0, =blk_avail
    add x0, x0, #4
    lsl x5, x4, #1
    strh wzr, [x0, x5]             /* ring[idx] = 0 */
    ldr x0, =blk_avail
    strh w3, [x0, #2]              /* avail.idx = 新 idx */
    dsb sy
    /* notify */
    ldr x0, =blk_base
    ldr x0, [x0]
    mov w1, #0
    str w1, [x0, #0x050]
    /* 轮询 used ring */
    ldr x0, =blk_used
    ldr x2, =blk_last_used
    ldrh w3, [x2]
    ldr x1, =1000000
2:  ldrh w5, [x0, #2]              /* used idx (w5 避免破坏 x2) */
    cmp w5, w3
    b.ne 4f
    mov w6, #0
5:  add w6, w6, #1
    cmp w6, #2000
    b.lt 5b
    sub x1, x1, #1
    cbnz x1, 2b
    mov w0, #0xFF                  /* 超时 */
    b 6f
4:  strh w5, [x2]                  /* last_used = used.idx */
    ldr x3, =blk_buf
    ldrb w0, [x3, #16+512]         /* status */
6:  msr daifclr, #2
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

/* ============ 极简文件系统 (HEXFS) ============ */
/* fs_ls: 列目录, x0=flags (bit0=-a 显示隐藏, bit1=-l 长格式) */
fs_ls:
    stp x29, x30, [sp, #-48]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x29, sp
    mov x22, x0                    /* flags */
    /* -a: 显示 . 和 .. */
    tbz w22, #0, ls_read_dir
    tbz w22, #1, ls_a_short
    ldr x0, =str_ls_dot_l
    bl uart_puts
    ldr x0, =str_ls_dotdot_l
    bl uart_puts
    b ls_read_dir
ls_a_short:
    ldr x0, =str_ls_dot
    bl uart_puts
    ldr x0, =str_ls_dotdot
    bl uart_puts
ls_read_dir:
    /* 读扇区 0, 拿文件数 */
    mov x0, #0
    bl blk_read
    ldr x0, =blk_buf
    ldr w20, [x0, #16+8]          /* 文件数 */
    /* 读扇区 1 (目录表) */
    mov x0, #1
    bl blk_read
    ldr x19, =blk_buf
    add x19, x19, #16             /* 目录表起始 */
    /* 遍历 */
    mov w21, #0
ls_loop:
    cmp w21, w20
    b.ge ls_done
    /* 隐藏文件过滤 */
    ldrb w0, [x19]
    cmp w0, #'.'
    b.ne ls_show
    tbz w22, #0, ls_next          /* 无 -a 时跳过隐藏文件 */
ls_show:
    tbz w22, #1, ls_short_fmt
    /* 长格式: -rw-r--r-- <size> <name>\r\n */
    ldr x0, =str_ls_perm
    bl uart_puts
    ldr w0, [x19, #16]
    bl print_dec
    mov w0, #' '
    bl uart_putc
    bl ls_print_name
    b ls_eol
ls_short_fmt:
    /* 短格式: <name> <size>\r\n (兼容原输出) */
    bl ls_print_name
    mov w0, #' '
    bl uart_putc
    ldr w0, [x19, #16]
    bl print_dec
ls_eol:
    ldr x0, =str_nl
    bl uart_puts
ls_next:
    add x19, x19, #32
    add w21, w21, #1
    b ls_loop
ls_done:
    ldp x19, x20, [sp, #16]
    ldp x21, x22, [sp, #32]
    ldp x29, x30, [sp], #48
    ret

/* ls_print_name: x19 = 目录条目指针, 打印 16 字节 name */
ls_print_name:
    stp x29, x30, [sp, #-16]!
    mov w9, #0
ls_pn:
    ldrb w0, [x19, w9, sxtw]
    cbz w0, ls_pn_ret
    bl uart_putc
    add w9, w9, #1
    cmp w9, #16
    b.lt ls_pn
ls_pn_ret:
    ldp x29, x30, [sp], #16
    ret

/* fs_cat: x0 = 文件名指针, 读并打印文件内容 */
fs_cat:
    stp x29, x30, [sp, #-48]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x29, sp
    mov x22, x0                    /* 文件名指针 */
    /* 读扇区 0 + 1 */
    mov x0, #0
    bl blk_read
    ldr x0, =blk_buf
    ldr w20, [x0, #16+8]          /* 文件数 */
    mov x0, #1
    bl blk_read
    ldr x19, =blk_buf
    add x19, x19, #16             /* 目录表 */
    /* 找文件名 */
    mov w21, #0
1:  cmp w21, w20
    b.ge 5f                       /* 没找到 */
    mov x0, x22
    mov x1, x19
    bl str_eq
    cbnz w0, 6f                   /* 找到 */
    add x19, x19, #32
    add w21, w21, #1
    b 1b
6:  /* 找到: 先保存 size + start_sector (blk_read 会覆盖 blk_buf) */
    ldr w20, [x19, #16]           /* size -> w20 (文件数已用完) */
    ldr w0, [x19, #20]            /* start_sector */
    mov x22, x0                   /* 存到 x22 (文件名已用完) */
    mov x0, x22
    bl blk_read
    ldr x21, =blk_buf
    add x21, x21, #16             /* 数据 */
    /* 打印内容 (size 在 w20) */
    mov w9, #0
7:  cmp w9, w20
    b.ge 8f
    ldrb w0, [x21, w9, sxtw]
    bl uart_putc
    add w9, w9, #1
    b 7b
8:  ldr x0, =str_nl
    bl uart_puts
    b 9f
5:  ldr x0, =str_nofile
    bl uart_puts
9:  ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

/* ============ UART 驱动 (PL011) ============ */
.section .text
/* 初始化 UART: 115200 8N1 */
uart_init:
    ldr x1, =0x09000000
    /* CR = 0 禁用 */
    mov w2, #0
    str w2, [x1, #0x30]
    /* IBRD=13, FBRD=1 (24MHz/16/115200) */
    mov w2, #13
    str w2, [x1, #0x24]
    mov w2, #1
    str w2, [x1, #0x28]
    /* LCRH = 8N1 (0x70) */
    mov w2, #0x70
    str w2, [x1, #0x2C]
    /* CR = RXE|TXE|UARTEN = 0x301 */
    mov w2, #0x301
    str w2, [x1, #0x30]
    ret

/* 输出一个字符: x0 = 字符 */
uart_putc:
    ldr x1, =0x09000018   /* UART_FR */
1:  ldr w2, [x1]
    and w2, w2, #0x20     /* TXFF bit 5 */
    cbnz w2, 1b
    ldr x1, =0x09000000   /* UART_DR */
    str w0, [x1]
    ret

/* 输出字符串: x0 = 指针 */
uart_puts:
    stp x19, x30, [sp, #-16]!
    mov x19, x0           /* x19 = 字符串指针 */
1:  ldrb w0, [x19]
    cbz w0, 2f
    bl uart_putc
    add x19, x19, #1
    b 1b
2:  ldp x19, x30, [sp], #16
    ret

/* 读一个字符: 返回 x0 */
uart_getc:
    ldr x1, =0x09000018   /* UART_FR */
1:  ldr w2, [x1]
    and w2, w2, #0x10     /* RXFE bit 4 */
    cbnz w2, 1b
    ldr x1, =0x09000000   /* UART_DR */
    ldr w0, [x1]
    and w0, w0, #0xFF
    ret

/* 读一行到缓冲区: x0 = buf, x1 = max */
uart_gets:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0           /* x19 = buf */
    mov x20, x1           /* x20 = max */
    mov w10, #0           /* w10 = index */
1:  cmp w10, w20
    b.ge 4f
    bl uart_getc
    /* 回车/换行结束 */
    cmp w0, #0x0D
    b.eq 3f
    cmp w0, #0x0A
    b.eq 3f
    /* 退格 */
    cmp w0, #8
    b.eq 2f
    cmp w0, #0x7F
    b.eq 2f
    /* 存字符 */
    strb w0, [x19, w10, sxtw]
    add w10, w10, #1
    bl uart_putc          /* 回显 */
    b 1b
2:  /* 退格处理 */
    cbz w10, 1b
    sub w10, w10, #1
    mov w0, #8
    bl uart_putc
    mov w0, #' '
    bl uart_putc
    mov w0, #8
    bl uart_putc
    b 1b
3:  /* 结束 */
    mov w0, #0x0D
    bl uart_putc
    mov w0, #0x0A
    bl uart_putc
4:  strb wzr, [x19, w10, sxtw]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

/* ============ 字符串工具 ============ */
/* starts_with: x0=buf, x1=cmd, buf以cmd开头且后跟空格/结尾返回1 */
starts_with:
1:  ldrb w2, [x0]
    ldrb w3, [x1]
    cbz w3, 2f
    cmp w2, w3
    b.ne 5f
    add x0, x0, #1
    add x1, x1, #1
    b 1b
2:  cmp w2, #' '
    b.eq 4f
    cmp w2, #0
    b.eq 4f
    b 5f
4:  mov w0, #1
    ret
5:  mov w0, #0
    ret

/* str_eq: x0=a, x1=b, 相等返回1 */
str_eq:
1:  ldrb w2, [x0]
    ldrb w3, [x1]
    cbz w2, 2f
    cbz w3, 3f
    cmp w2, w3
    b.ne 3f
    add x0, x0, #1
    add x1, x1, #1
    b 1b
2:  cbz w3, 4f
3:  mov w0, #0
    ret
4:  mov w0, #1
    ret

/* ============ 数值输出 ============ */
/* 输出 32 位十六进制: x0 = 值 */
print_hex8:
    stp x19, x30, [sp, #-16]!
    mov w19, w0           /* w19 = 值 */
    mov w10, #28          /* 从 bit 28 开始 */
1:  lsr w0, w19, w10
    and w0, w0, #0xF
    cmp w0, #10
    b.lt 2f
    add w0, w0, #'A' - 10
    b 3f
2:  add w0, w0, #'0'
3:  bl uart_putc
    subs w10, w10, #4
    b.ge 1b
    ldp x19, x30, [sp], #16
    ret

/* 输出无符号十进制: x0 = 值 */
print_dec:
    stp x19, x20, [sp, #-80]!
    stp x21, x22, [sp, #16]
    stp x23, x30, [sp, #32]
    mov w19, w0
    mov w10, #0           /* 数字位数 */
    cbz w19, 3f
1:  /* 反复除10 */
    mov w0, w19
    mov w1, #10
    udiv w20, w0, w1
    msub w21, w20, w1, w0  /* w21 = 余数 */
    add w21, w21, #'0'
    add x22, sp, #48       /* 数字栈基址 */
    strb w21, [x22, w10, sxtw]
    add w10, w10, #1
    mov w19, w20
    cbnz w19, 1b
    sub w10, w10, #1
2:  add x22, sp, #48
    ldrb w0, [x22, w10, sxtw]
    bl uart_putc
    subs w10, w10, #1
    b.ge 2b
    b 4f
3:  mov w0, #'0'
    bl uart_putc
4:  ldp x23, x30, [sp, #32]
    ldp x21, x22, [sp, #16]
    ldp x19, x20, [sp], #80
    ret

/* ============ 启动日志 ============ */
.section .rodata
str_codeworld:  .asciz "Hello CodeWorld\r\n"
str_copy:       .asciz "HexOS Copyright (c) 2026 DSH. All rights reserved.\r\n"
str_init1:      .asciz "[INIT] boot sequence started\r\n"
str_ok1:        .asciz "[OK] PL011 UART driver -> 0x01\r\n"
str_ok2:        .asciz "[OK] stack & BSS -> 0x02\r\n"
str_ok3:        .asciz "[OK] shell parser -> 0x03\r\n"
str_ok4:        .asciz "[OK] MMIO bus -> 0x04\r\n"
str_init2:      .asciz "[INIT] all systems nominal\r\n\r\n"

.section .text
boot_log:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x0, =str_codeworld
    bl uart_puts
    ldr x0, =str_copy
    bl uart_puts
    ldr x0, =str_init1
    bl uart_puts
    ldr x0, =str_ok1
    bl uart_puts
    ldr x0, =str_ok2
    bl uart_puts
    ldr x0, =str_ok3
    bl uart_puts
    ldr x0, =str_ok4
    bl uart_puts
    ldr x0, =str_init2
    bl uart_puts
    ldp x29, x30, [sp], #16
    ret

/* ============ virtio-net 检测 ============ */
/* print_hex2: 打印 x0 低字节的 2 位十六进制 */
print_hex2:
    stp x19, x30, [sp, #-16]!
    mov w19, w0
    and w19, w19, #0xFF
    lsr w0, w19, #4
    and w0, w0, #0xF
    cmp w0, #10
    b.lt 1f
    add w0, w0, #'A' - 10
    b 2f
1:  add w0, w0, #'0'
2:  bl uart_putc
    mov w0, w19
    and w0, w0, #0xF
    cmp w0, #10
    b.lt 3f
    add w0, w0, #'A' - 10
    b 4f
3:  add w0, w0, #'0'
4:  bl uart_putc
    ldp x19, x30, [sp], #16
    ret

/* virtio_init: 扫描 virtio MMIO 找 virtio-net 并打印 MAC */
virtio_init:
    stp x29, x30, [sp, #-48]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x29, sp
    ldr x20, =0x0a000000           /* virtio MMIO base */
    mov w21, #0                    /* slot = 0 */
1:  cmp w21, #32
    b.ge 9f
    /* magic value */
    ldr w0, [x20]
    ldr w1, =0x74726976
    cmp w0, w1
    b.ne 8f
    /* device id */
    ldr w0, [x20, #0x008]
    mov w22, w0                    /* 保存 device id */
    cmp w22, #1                    /* 1 = net */
    b.ne 8f
    /* 找到 virtio-net! 打印 */
    ldr x0, =str_vnet
    bl uart_puts
    /* MAC: config space 0x100 起 6 字节 */
    ldrb w0, [x20, #0x100]
    bl print_hex2
    mov w0, #':'
    bl uart_putc
    ldrb w0, [x20, #0x101]
    bl print_hex2
    mov w0, #':'
    bl uart_putc
    ldrb w0, [x20, #0x102]
    bl print_hex2
    mov w0, #':'
    bl uart_putc
    ldrb w0, [x20, #0x103]
    bl print_hex2
    mov w0, #':'
    bl uart_putc
    ldrb w0, [x20, #0x104]
    bl print_hex2
    mov w0, #':'
    bl uart_putc
    ldrb w0, [x20, #0x105]
    bl print_hex2
    ldr x0, =str_nl
    bl uart_puts
    /* 保存 base 并初始化设备 */
    ldr x1, =net_base
    str x20, [x1]
    mov x0, x20
    bl virtio_net_init
    b 10f
8:  add x20, x20, #0x200
    add w21, w21, #1
    b 1b
9:  ldr x0, =str_nonet
    bl uart_puts
10: ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

/* virtio_net_init: x0 = virtio-net MMIO base, 执行 status 状态机 */
virtio_net_init:
    stp x29, x30, [sp, #-32]!
    stp x19, x20, [sp, #16]
    mov x29, sp
    mov x20, x0                    /* x20 = base */
    /* 1. reset */
    mov w1, #0
    str w1, [x20, #0x070]
    /* 2. ACKNOWLEDGE */
    mov w1, #1
    str w1, [x20, #0x070]
    /* 3. 读 device features (ACK 后、DRIVER 前) */
    mov w1, #0
    str w1, [x20, #0x014]          /* features sel = 0 */
    ldr w2, [x20, #0x010]          /* features low */
    mov w19, w2                    /* 保存 (bl 会破坏 w2) */
    ldr x0, =str_feat
    bl uart_puts
    mov w0, w19
    bl print_hex8
    ldr x0, =str_nl
    bl uart_puts
    /* 4. 写 guest features */
    mov w1, #0
    str w1, [x20, #0x024]          /* guest sel = 0 */
    str w19, [x20, #0x020]         /* guest features = 保存的值 */
    /* 5. DRIVER (legacy 无 FEATURES_OK) */
    mov w1, #3                     /* ACK | DRIVER */
    str w1, [x20, #0x070]
    /* 6. GuestPageSize = 4096 */
    mov w1, #4096
    str w1, [x20, #0x028]
    /* 7. RX queue (0) */
    mov w1, #0
    str w1, [x20, #0x030]          /* QueueSel = 0 */
    mov w1, #16
    str w1, [x20, #0x038]          /* QueueNum = 16 */
    mov w1, #4096
    str w1, [x20, #0x03c]          /* QueueAlign = 4096 */
    ldr x2, =virtq_desc
    lsr x2, x2, #12                /* PFN = addr >> 12 */
    str w2, [x20, #0x040]          /* QueuePFN */
    /* 8. TX queue (1) */
    mov w1, #1
    str w1, [x20, #0x030]          /* QueueSel = 1 */
    mov w1, #16
    str w1, [x20, #0x038]          /* QueueNum = 16 */
    mov w1, #4096
    str w1, [x20, #0x03c]          /* QueueAlign */
    ldr x2, =virtq_txdesc
    lsr x2, x2, #12
    str w2, [x20, #0x040]          /* QueuePFN */
    /* 8.5 初始化 RX virtqueue (DRIVER_OK 前) */
    bl net_rx_init
    /* 9. DRIVER_OK (status = 7) */
    mov w1, #7
    str w1, [x20, #0x070]
    /* 10. 读 status 验证 */
    ldr w1, [x20, #0x070]
    mov w19, w1                    /* 保存 */
    ldr x0, =str_stat
    bl uart_puts
    mov w0, w19
    bl print_hex8
    ldr x0, =str_nl
    bl uart_puts
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

/* net_rx_init: 初始化 RX virtqueue (descriptor + available ring) */
net_rx_init:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    /* descriptor[0]: addr=net_rxbuf, len=2048, flags=WRITE(0x02), next=0 */
    ldr x0, =virtq_desc
    ldr x1, =net_rxbuf
    str x1, [x0, #0]               /* addr (8字节) */
    mov w2, #2048
    str w2, [x0, #8]               /* len (4字节) */
    mov w2, #0x02                  /* WRITE */
    strh w2, [x0, #12]             /* flags (2字节) */
    strh wzr, [x0, #14]            /* next = 0 */
    /* available ring: flags=0, idx=1, ring[0]=0 */
    ldr x0, =virtq_avail
    strh wzr, [x0, #0]             /* flags = 0 */
    mov w2, #1
    strh w2, [x0, #2]              /* idx = 1 */
    strh wzr, [x0, #4]             /* ring[0] = descriptor 0 */
    /* 初始化 rx_avail_idx = 1, last_used = 0 */
    ldr x0, =rx_avail_idx
    mov w2, #1
    strh w2, [x0]
    ldr x0, =rx_last_used
    strh wzr, [x0]
    ldp x29, x30, [sp], #16
    ret

/* net_tx: x0 = 包长度, 发送 net_txbuf 内容 */
net_tx:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov w19, w0                    /* 包长度 */
    /* TX descriptor[0]: addr=net_txbuf, len=包长, flags=0, next=0 */
    ldr x0, =virtq_txdesc
    ldr x1, =net_txbuf
    str x1, [x0, #0]               /* addr */
    str w19, [x0, #8]              /* len */
    strh wzr, [x0, #12]            /* flags = 0 (device 读) */
    strh wzr, [x0, #14]            /* next */
    /* available idx 递增 */
    ldr x0, =tx_avail_idx
    ldrh w2, [x0]                  /* 当前 idx */
    add w3, w2, #1                 /* 新 idx */
    strh w3, [x0]                  /* 保存 */
    and w4, w2, #0xF               /* ring 位置 = idx % 16 */
    ldr x0, =virtq_txavail
    add x0, x0, #4                 /* ring[] 在 offset 4 */
    lsl x5, x4, #1                 /* 偏移 = idx * 2 */
    strh wzr, [x0, x5]             /* ring[idx] = descriptor 0 */
    ldr x0, =virtq_txavail
    strh w3, [x0, #2]              /* avail.idx = 新 idx */
    /* notify TX queue (QueueNotify = 1) */
    ldr x0, =net_base
    ldr x0, [x0]                   /* net base */
    mov w1, #1
    str w1, [x0, #0x050]
    ldp x29, x30, [sp], #16
    ret

/* net_poll: 轮询 RX, 返回新包长度到 x0 (无新包返回 0) */
net_poll:
    stp x29, x30, [sp, #-32]!
    stp x19, x20, [sp, #16]
    mov x29, sp
    ldr x0, =virtq_used
    ldrh w1, [x0, #2]              /* used idx */
    ldr x2, =rx_last_used
    ldrh w3, [x2]                  /* last idx */
    cmp w1, w3
    b.eq 1f                        /* 无新包 */
    /* 有新包: 读 ring[last].len (offset 8 + last*8) */
    lsl w4, w3, #3                 /* last*8 */
    add w4, w4, #8                 /* 8 + last*8 */
    ldrh w19, [x0, x4]             /* ring[last].len */
    strh w1, [x2]                  /* 更新 last */
    /* 重新填 RX available ring (放回 descriptor 0) */
    ldr x0, =rx_avail_idx
    ldrh w2, [x0]                  /* 当前 avail idx */
    add w3, w2, #1                 /* 新 idx */
    strh w3, [x0]                  /* 保存 */
    and w4, w2, #0xF               /* ring 位置 */
    ldr x0, =virtq_avail
    add x0, x0, #4
    lsl x5, x4, #1
    strh wzr, [x0, x5]             /* ring[idx] = descriptor 0 */
    ldr x0, =virtq_avail
    strh w3, [x0, #2]              /* avail.idx = 新 idx */
    mov w0, w19                    /* 返回 len */
    b 2f
1:  mov w0, #0
2:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

/* arp_parse: 从 net_rxbuf 提取 ARP reply 的源 MAC (gateway MAC) 到 gw_mac */
arp_parse:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x0, =net_rxbuf
    add x0, x0, #34               /* 源 MAC 在 offset 34 (12 HDR + 14 eth + 8 arp) */
    ldr x1, =gw_mac
    mov w2, #0
1:  ldrb w3, [x0], #1
    strb w3, [x1], #1
    add w2, w2, #1
    cmp w2, #6
    b.lt 1b
    ldp x29, x30, [sp], #16
    ret

/* dhcp_parse: 从 net_rxbuf 提取 DHCP offer 的 yiaddr (分配 IP) 到 my_ip */
dhcp_parse:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x0, =net_rxbuf
    add x0, x0, #70               /* yiaddr 在 offset 70 (12+14+20+8+16) */
    ldr x1, =my_ip
    mov w2, #0
1:  ldrb w3, [x0], #1
    strb w3, [x1], #1
    add w2, w2, #1
    cmp w2, #4
    b.lt 1b
    ldp x29, x30, [sp], #16
    ret

/* arp_handle: 检查收到的包, 若是 ARP request(问本机) 则回 ARP reply.
   返回 x0=1 表示已处理, x0=0 表示不是 ARP request */
arp_handle:
    stp x29, x30, [sp, #-32]!
    stp x19, x20, [sp, #16]
    mov x29, sp
    ldr x20, =net_rxbuf
    /* 调试: 打印 offset 24-25, 32-33, 50-53 */
    ldr x0, =str_dbg
    bl uart_puts
    ldrb w0, [x20, #24]
    bl print_hex2
    ldrb w0, [x20, #25]
    bl print_hex2
    mov w0, #' '
    bl uart_putc
    ldrb w0, [x20, #32]
    bl print_hex2
    ldrb w0, [x20, #33]
    bl print_hex2
    mov w0, #' '
    bl uart_putc
    ldrb w0, [x20, #50]
    bl print_hex2
    ldrb w0, [x20, #53]
    bl print_hex2
    ldr x0, =str_nl
    bl uart_puts
    /* 以太网类型 offset 24=0x08, 25=0x06 (大端, 用 ldrb) */
    ldrb w1, [x20, #24]
    cmp w1, #0x08
    b.ne 9f
    ldrb w1, [x20, #25]
    cmp w1, #0x06
    b.ne 9f
    /* ARP 操作 offset 32=0x00, 33=0x01 (request) */
    ldrb w1, [x20, #33]
    cmp w1, #1
    b.ne 9f
    /* 目标 IP offset 50-53 = 本机 10.0.2.15 (0A 00 02 0F) */
    ldrb w1, [x20, #50]
    cmp w1, #0x0A
    b.ne 9f
    ldrb w1, [x20, #53]
    cmp w1, #0x0F
    b.ne 9f
    /* 构造 ARP reply 到 net_txbuf */
    ldr x19, =net_txbuf
    /* HDR 12 字节 0 */
    mov w3, #0
1:  strb wzr, [x19], #1
    add w3, w3, #1
    cmp w3, #12
    b.lt 1b
    /* 目标 MAC = request 源 MAC (offset 18-23) */
    add x0, x20, #18
    mov w3, #0
2:  ldrb w4, [x0], #1
    strb w4, [x19], #1
    add w3, w3, #1
    cmp w3, #6
    b.lt 2b
    /* 源 MAC = 本机 52 54 00 12 34 56 */
    ldr x0, =mac_const
    mov w3, #0
3:  ldrb w4, [x0], #1
    strb w4, [x19], #1
    add w3, w3, #1
    cmp w3, #6
    b.lt 3b
    /* 类型 0806 */
    mov w4, #0x08
    strb w4, [x19], #1
    mov w4, #0x06
    strb w4, [x19], #1
    /* 硬件 0001 协议 0800 长度 6 4 操作 0002 */
    mov w4, #0x00; strb w4, [x19], #1
    mov w4, #0x01; strb w4, [x19], #1
    mov w4, #0x08; strb w4, [x19], #1
    mov w4, #0x00; strb w4, [x19], #1
    mov w4, #0x06; strb w4, [x19], #1
    mov w4, #0x04; strb w4, [x19], #1
    mov w4, #0x00; strb w4, [x19], #1
    mov w4, #0x02; strb w4, [x19], #1   /* 操作 reply */
    /* 源 MAC 本机 */
    ldr x0, =mac_const
    mov w3, #0
4:  ldrb w4, [x0], #1
    strb w4, [x19], #1
    add w3, w3, #1
    cmp w3, #6
    b.lt 4b
    /* 源 IP 本机 0A 00 02 0F */
    mov w4, #0x0A; strb w4, [x19], #1
    mov w4, #0x00; strb w4, [x19], #1
    mov w4, #0x02; strb w4, [x19], #1
    mov w4, #0x0F; strb w4, [x19], #1
    /* 目标 MAC = request 源 MAC (offset 18-23) */
    add x0, x20, #18
    mov w3, #0
5:  ldrb w4, [x0], #1
    strb w4, [x19], #1
    add w3, w3, #1
    cmp w3, #6
    b.lt 5b
    /* 目标 IP = request 源 IP (offset 40-43) */
    add x0, x20, #40
    mov w3, #0
6:  ldrb w4, [x0], #1
    strb w4, [x19], #1
    add w3, w3, #1
    cmp w3, #4
    b.lt 6b
    /* 发送 ARP reply (54 字节 = 12 HDR + 42 帧) */
    mov w0, #54
    bl net_tx
    mov w0, #1
    b 10f
9:  mov w0, #0
10: ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

/* tcp_parse: 从 SYN-ACK 提取 server seq 到 server_seq */
tcp_parse:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x0, =net_rxbuf
    add x0, x0, #50               /* server seq 在 offset 50 (12+14+20+4) */
    ldr x1, =server_seq
    mov w2, #0
1:  ldrb w3, [x0], #1
    strb w3, [x1], #1
    add w2, w2, #1
    cmp w2, #4
    b.lt 1b
    ldp x29, x30, [sp], #16
    ret

/* checksum: x0=数据地址, x1=字节数, 返回 x0=16位校验和 (反码求和取反) */
checksum:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    mov x2, #0                    /* sum = 0 */
    mov w3, #0                    /* i = 0 */
1:  cmp w3, w1                    /* i < len */
    b.ge 3f
    ldrb w4, [x0, x3]             /* 高字节 */
    add w3, w3, #1
    lsl w4, w4, #8
    cmp w3, w1
    b.ge 2f                       /* 奇数长度, padding 0 */
    ldrb w5, [x0, x3]             /* 低字节 */
    add w3, w3, #1
    add w4, w4, w5
2:  add x2, x2, x4
    b 1b
3:  /* 进位回卷 */
    lsr w4, w2, #16
    and w2, w2, #0xFFFF
    add w2, w2, w4
    lsr w4, w2, #16
    add w2, w2, w4
    /* 取反 */
    mvn w0, w2
    and w0, w0, #0xFFFF
    ldp x29, x30, [sp], #16
    ret

/* tcp_ack: 构造并发送 TCP ACK (seq=2, ack=server_seq+1) */
tcp_ack:
    stp x29, x30, [sp, #-48]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x29, sp
    ldr x21, =net_txbuf
    /* HDR 12 字节 0 */
    mov w3, #0
1:  strb wzr, [x21], #1
    add w3, w3, #1
    cmp w3, #12
    b.lt 1b
    /* eth: 目标 MAC gateway + 源 MAC 本机 + 类型 0800 */
    ldr x0, =gw_mac
    mov w3, #0
2:  ldrb w4, [x0], #1
    strb w4, [x21], #1
    add w3, w3, #1
    cmp w3, #6
    b.lt 2b
    ldr x0, =mac_const
    mov w3, #0
3:  ldrb w4, [x0], #1
    strb w4, [x21], #1
    add w3, w3, #1
    cmp w3, #6
    b.lt 3b
    mov w4, #0x08; strb w4, [x21], #1
    mov w4, #0x00; strb w4, [x21], #1
    /* ip 头 (20 字节, 校验和先 0) */
    mov w4, #0x45; strb w4, [x21], #1
    mov w4, #0x00; strb w4, [x21], #1
    mov w4, #0x00; strb w4, [x21], #1
    mov w4, #0x28; strb w4, [x21], #1   /* 总长 40 = 20+20 */
    mov w4, #0x00; strb w4, [x21], #1
    mov w4, #0x01; strb w4, [x21], #1
    mov w4, #0x00; strb w4, [x21], #1
    mov w4, #0x00; strb w4, [x21], #1
    mov w4, #0x40; strb w4, [x21], #1
    mov w4, #0x06; strb w4, [x21], #1   /* TCP */
    mov w4, #0x00; strb w4, [x21], #1
    mov w4, #0x00; strb w4, [x21], #1   /* 校验和先0 */
    mov w4, #0x0A; strb w4, [x21], #1
    mov w4, #0x00; strb w4, [x21], #1
    mov w4, #0x02; strb w4, [x21], #1
    mov w4, #0x0F; strb w4, [x21], #1   /* 源 IP 10.0.2.15 */
    mov w4, #0x0A; strb w4, [x21], #1
    mov w4, #0x00; strb w4, [x21], #1
    mov w4, #0x02; strb w4, [x21], #1
    mov w4, #0x03; strb w4, [x21], #1   /* 目标 IP 10.0.2.3 */
    /* tcp 头 (20 字节) */
    mov w4, #0x30; strb w4, [x21], #1
    mov w4, #0x39; strb w4, [x21], #1   /* 源端口 12345 */
    mov w4, #0x00; strb w4, [x21], #1
    mov w4, #0x35; strb w4, [x21], #1   /* 目标端口 53 */
    mov w4, #0x00; strb w4, [x21], #1
    mov w4, #0x00; strb w4, [x21], #1
    mov w4, #0x00; strb w4, [x21], #1
    mov w4, #0x02; strb w4, [x21], #1   /* seq = 2 */
    /* ack = server_seq + 1 */
    ldr x0, =server_seq
    ldrb w4, [x0, #0]; strb w4, [x21], #1
    ldrb w4, [x0, #1]; strb w4, [x21], #1
    ldrb w4, [x0, #2]; strb w4, [x21], #1
    ldrb w4, [x0, #3]
    add w4, w4, #1
    strb w4, [x21], #1               /* ack 低字节 +1 */
    mov w4, #0x50; strb w4, [x21], #1
    mov w4, #0x10; strb w4, [x21], #1   /* ACK */
    mov w4, #0xFF; strb w4, [x21], #1
    mov w4, #0xFF; strb w4, [x21], #1   /* 窗口 */
    mov w4, #0x00; strb w4, [x21], #1
    mov w4, #0x00; strb w4, [x21], #1   /* 校验和先0 */
    mov w4, #0x00; strb w4, [x21], #1
    mov w4, #0x00; strb w4, [x21], #1   /* 紧急指针 */
    /* 计算 TCP 校验和: 伪头 + tcp */
    /* tcp 在 net_txbuf offset 46 */
    ldr x22, =net_txbuf
    add x22, x22, #46               /* tcp 头开始 */
    /* 伪头: 源IP + 目标IP + 0 + 6 + tcp长度(20) */
    /* 用栈临时区构造伪头 */
    sub sp, sp, #32
    mov x0, sp
    mov w4, #0x0A; strb w4, [x0, #0]
    mov w4, #0x00; strb w4, [x0, #1]
    mov w4, #0x02; strb w4, [x0, #2]
    mov w4, #0x0F; strb w4, [x0, #3]
    mov w4, #0x0A; strb w4, [x0, #4]
    mov w4, #0x00; strb w4, [x0, #5]
    mov w4, #0x02; strb w4, [x0, #6]
    mov w4, #0x03; strb w4, [x0, #7]
    mov w4, #0x00; strb w4, [x0, #8]
    mov w4, #0x06; strb w4, [x0, #9]
    mov w4, #0x00; strb w4, [x0, #10]
    mov w4, #0x14; strb w4, [x0, #11]  /* tcp 长度 20 */
    /* 伪头(12) + tcp(20) 一起校验 */
    /* 简单起见: 分两段累加, 这里直接复制 tcp 到伪头后面 */
    mov x0, sp
    add x0, x0, #12
    mov w3, #0
4:  ldrb w4, [x22, x3]
    strb w4, [x0, x3]
    add w3, w3, #1
    cmp w3, #20
    b.lt 4b
    mov x0, sp
    mov w1, #32                   /* 伪头12 + tcp20 */
    bl checksum
    mov w20, w0                   /* TCP 校验和 */
    /* 写回 TCP 校验和 (offset 62-63 = 12+14+20+16) */
    ldr x0, =net_txbuf
    mov w4, w20
    lsr w5, w4, #8
    strb w5, [x0, #62]
    strb w4, [x0, #63]
    add sp, sp, #32
    /* 计算 IPv4 校验和 (ip 头 offset 26-45) */
    ldr x0, =net_txbuf
    add x0, x0, #26
    mov w1, #20
    bl checksum
    mov w20, w0
    /* 写回 IPv4 校验和 (offset 36-37) */
    ldr x0, =net_txbuf
    mov w4, w20
    lsr w5, w4, #8
    strb w5, [x0, #36]
    strb w4, [x0, #37]
    /* 发送 ACK (66 字节 = 12+14+20+20) */
    mov w0, #66
    bl net_tx
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

/* http_get: 构造并发送 HTTP GET (含数据, seq=2, ack=server_seq+1) */
http_get:
    stp x29, x30, [sp, #-48]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x29, sp
    /* 复制模板 119 字节 */
    ldr x0, =net_txbuf
    ldr x1, =http_get_tpl
    mov w2, #0
1:  ldrb w3, [x1, w2, sxtw]
    strb w3, [x0, w2, sxtw]
    add w2, w2, #1
    cmp w2, #131
    b.lt 1b
    /* 填 ack = server_seq + 1 (offset 54-57) */
    ldr x0, =net_txbuf
    ldr x1, =server_seq
    ldrb w4, [x1, #0]; strb w4, [x0, #54]
    ldrb w4, [x1, #1]; strb w4, [x0, #55]
    ldrb w4, [x1, #2]; strb w4, [x0, #56]
    ldrb w4, [x1, #3]
    add w4, w4, #1
    strb w4, [x0, #57]
    /* 计算 TCP 校验和: 伪头(12) + tcp+data(73) = 85 字节 */
    sub sp, sp, #96
    mov x0, sp
    mov w4, #0x0A; strb w4, [x0, #0]
    mov w4, #0x00; strb w4, [x0, #1]
    mov w4, #0x02; strb w4, [x0, #2]
    mov w4, #0x0F; strb w4, [x0, #3]
    mov w4, #0x0A; strb w4, [x0, #4]
    mov w4, #0x00; strb w4, [x0, #5]
    mov w4, #0x02; strb w4, [x0, #6]
    mov w4, #0x02; strb w4, [x0, #7]
    mov w4, #0x00; strb w4, [x0, #8]
    mov w4, #0x06; strb w4, [x0, #9]
    mov w4, #0x00; strb w4, [x0, #10]
    mov w4, #0x55; strb w4, [x0, #11]   /* 73 */
    ldr x1, =net_txbuf
    add x1, x1, #46
    add x0, x0, #12
    mov w2, #0
2:  ldrb w3, [x1, w2, sxtw]
    strb w3, [x0, w2, sxtw]
    add w2, w2, #1
    cmp w2, #85
    b.lt 2b
    mov x0, sp
    mov w1, #97
    bl checksum
    mov w20, w0
    ldr x0, =net_txbuf
    mov w4, w20
    lsr w5, w4, #8
    strb w5, [x0, #62]
    strb w4, [x0, #63]
    add sp, sp, #96
    /* 计算 IPv4 校验和 */
    ldr x0, =net_txbuf
    add x0, x0, #26
    mov w1, #20
    bl checksum
    mov w20, w0
    ldr x0, =net_txbuf
    mov w4, w20
    lsr w5, w4, #8
    strb w5, [x0, #36]
    strb w4, [x0, #37]
    /* 发送 119 字节 */
    mov w0, #131
    bl net_tx
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

.section .rodata
http_get_tpl:
    .byte 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    .byte 0x52,0x55,0x0A,0x00,0x02,0x02,0x52,0x54,0x00,0x12,0x34,0x56
    .byte 0x08,0x00,0x45,0x00,0x00,0x69,0x00,0x01,0x00,0x00,0x40,0x06
    .byte 0x00,0x00,0x0A,0x00,0x02,0x0F,0x0A,0x00,0x02,0x02,0x30,0x39
    .byte 0x1F,0x90,0x00,0x00,0x00,0x02,0x00,0x00,0x00,0x00,0x50,0x18
    .byte 0xFF,0xFF,0x00,0x00,0x00,0x00,0x47,0x45,0x54,0x20,0x2F,0x64
    .byte 0x6F,0x77,0x6E,0x6C,0x6F,0x61,0x64,0x2E,0x74,0x78,0x74,0x20
    .byte 0x48,0x54,0x54,0x50,0x2F,0x31,0x2E,0x31,0x0D,0x0A,0x48,0x6F
    .byte 0x73,0x74,0x3A,0x20,0x31,0x30,0x2E,0x30,0x2E,0x32,0x2E,0x32
    .byte 0x0D,0x0A,0x43,0x6F,0x6E,0x6E,0x65,0x63,0x74,0x69,0x6F,0x6E
    .byte 0x3A,0x20,0x63,0x6C,0x6F,0x73,0x65,0x0D,0x0A,0x0D,0x0A

.section .text
/* nettest: 构造 ARP request, 发送, 轮询收包 */
nettest:
    stp x29, x30, [sp, #-32]!
    stp x19, x20, [sp, #16]
    mov x29, sp
    /* 复制 ARP request (42 字节) 到 net_txbuf */
    ldr x0, =net_txbuf
    ldr x1, =arp_req
    mov w2, #0
1:  ldrb w3, [x1, w2, sxtw]
    strb w3, [x0, w2, sxtw]
    add w2, w2, #1
    cmp w2, #72
    b.lt 1b
    /* 发送前打印帧前 14 字节 */
    ldr x19, =net_txbuf
    mov w9, #0
6:  ldrb w0, [x19, w9, sxtw]
    bl print_hex2
    mov w0, #' '
    bl uart_putc
    add w9, w9, #1
    cmp w9, #42
    b.lt 6b
    ldr x0, =str_nl
    bl uart_puts
    /* 发送 */
    ldr x0, =str_tx
    bl uart_puts
    mov w0, #72
    bl net_tx
    /* 延时 (忙等) */
    ldr w10, =100000
    mov w9, #0
9:  add w9, w9, #1
    cmp w9, w10
    b.lt 9b
    /* 读 InterruptStatus 调试 */
    ldr x0, =net_base
    ldr x0, [x0]
    ldr w1, [x0, #0x060]
    mov w19, w1
    ldr x0, =str_irq
    bl uart_puts
    mov w0, w19
    bl print_hex8
    ldr x0, =str_nl
    bl uart_puts
    /* ACK 中断 */
    ldr x0, =net_base
    ldr x0, [x0]
    ldr w1, [x0, #0x060]
    str w1, [x0, #0x064]          /* InterruptACK = IRQ */
    /* 打印 RX used ring raw */
    ldr x0, =virtq_used
    ldrh w1, [x0, #0]
    mov w19, w1
    ldr x0, =str_usedflags
    bl uart_puts
    mov w0, w19
    bl print_hex8
    ldr x0, =str_nl
    bl uart_puts
    ldr x0, =virtq_used
    ldrh w1, [x0, #2]
    mov w19, w1
    ldr x0, =str_usedidx
    bl uart_puts
    mov w0, w19
    bl print_hex8
    ldr x0, =str_nl
    bl uart_puts
    /* 打印 RX available ring */
    ldr x0, =virtq_avail
    ldrh w1, [x0, #0]
    mov w19, w1
    ldr x0, =str_availflags
    bl uart_puts
    mov w0, w19
    bl print_hex8
    ldr x0, =str_nl
    bl uart_puts
    ldr x0, =virtq_avail
    ldrh w1, [x0, #2]
    mov w19, w1
    ldr x0, =str_availidx
    bl uart_puts
    mov w0, w19
    bl print_hex8
    ldr x0, =str_nl
    bl uart_puts
    ldr x0, =virtq_avail
    ldrh w1, [x0, #4]
    mov w19, w1
    ldr x0, =str_availring
    bl uart_puts
    mov w0, w19
    bl print_hex8
    ldr x0, =str_nl
    bl uart_puts
    /* 打印 net_rxbuf 前 16 字节 */
    ldr x19, =net_rxbuf
    mov w9, #0
7:  ldrb w0, [x19, w9, sxtw]
    bl print_hex2
    mov w0, #' '
    bl uart_putc
    add w9, w9, #1
    cmp w9, #16
    b.lt 7b
    ldr x0, =str_nl
    bl uart_puts
    /* 读 TX used idx 和 RX used idx */
    ldr x0, =virtq_txdesc
    mov w19, w0
    ldr x0, =str_txdesc
    bl uart_puts
    mov w0, w19
    bl print_hex8
    ldr x0, =str_nl
    bl uart_puts
    ldr x0, =virtq_desc
    mov w19, w0
    ldr x0, =str_rxdesc
    bl uart_puts
    mov w0, w19
    bl print_hex8
    ldr x0, =str_nl
    bl uart_puts
    ldr x0, =virtq_txused
    ldrh w1, [x0, #2]
    mov w19, w1
    ldr x0, =str_txused
    bl uart_puts
    mov w0, w19
    bl print_dec
    ldr x0, =str_nl
    bl uart_puts
    ldr x0, =virtq_used
    ldrh w1, [x0, #2]
    mov w19, w1
    ldr x0, =str_rxused
    bl uart_puts
    mov w0, w19
    bl print_dec
    ldr x0, =str_nl
    bl uart_puts
    /* 轮询收包 (最多 200 次, 带延时) */
    mov w19, #0
2:  bl net_poll
    cmp w0, #0
    b.ne 3f
    /* 忙等延时 */
    ldr w11, =50000
    mov w8, #0
8:  add w8, w8, #1
    cmp w8, w11
    b.lt 8b
    add w19, w19, #1
    cmp w19, #200
    b.lt 2b
    ldr x0, =str_timeout
    bl uart_puts
    b 4f
3:  /* 收到包, 打印长度 + 解析 gateway MAC */
    mov w20, w0
    ldr x0, =str_got
    bl uart_puts
    mov w0, w20
    bl print_dec
    ldr x0, =str_nl
    bl uart_puts
    /* 解析 ARP reply, 提取 gateway MAC */
    bl arp_parse
    ldr x0, =str_gwmac
    bl uart_puts
    ldr x19, =gw_mac
    mov w9, #0
5:  ldrb w0, [x19, w9, sxtw]
    bl print_hex2
    add w9, w9, #1
    cmp w9, #6
    b.ge 6f
    mov w0, #':'
    bl uart_putc
    b 5b
6:  ldr x0, =str_nl
    bl uart_puts
4:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

/* pingtest: 构造 ICMP echo request, 发送, 轮询收 reply */
pingtest:
    stp x29, x30, [sp, #-32]!
    stp x19, x20, [sp, #16]
    mov x29, sp
    /* 复制 ping_req (86 字节) 到 net_txbuf */
    ldr x0, =net_txbuf
    ldr x1, =ping_req
    mov w2, #0
1:  ldrb w3, [x1, w2, sxtw]
    strb w3, [x0, w2, sxtw]
    add w2, w2, #1
    cmp w2, #86
    b.lt 1b
    /* 发送 */
    ldr x0, =str_ping
    bl uart_puts
    mov w0, #86
    bl net_tx
    /* 轮询收包 */
    mov w19, #0
2:  bl net_poll
    cmp w0, #0
    b.ne 3f
    ldr w11, =50000
    mov w8, #0
8:  add w8, w8, #1
    cmp w8, w11
    b.lt 8b
    add w19, w19, #1
    cmp w19, #300
    b.lt 2b
    ldr x0, =str_timeout
    bl uart_puts
    b 4f
3:  mov w20, w0
    ldr x0, =str_got
    bl uart_puts
    mov w0, w20
    bl print_dec
    ldr x0, =str_nl
    bl uart_puts
4:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

/* dhcptest: 发送 DHCP discover, 轮询收 offer */
dhcptest:
    stp x29, x30, [sp, #-32]!
    stp x19, x20, [sp, #16]
    mov x29, sp
    /* 复制 dhcp_req (298 字节) */
    ldr x0, =net_txbuf
    ldr x1, =dhcp_req
    mov w2, #0
1:  ldrb w3, [x1, w2, sxtw]
    strb w3, [x0, w2, sxtw]
    add w2, w2, #1
    cmp w2, #298
    b.lt 1b
    /* 发送 */
    ldr x0, =str_dhcp
    bl uart_puts
    mov w0, #298
    bl net_tx
    /* 轮询收包 */
    mov w19, #0
2:  bl net_poll
    cmp w0, #0
    b.ne 3f
    ldr w11, =50000
    mov w8, #0
8:  add w8, w8, #1
    cmp w8, w11
    b.lt 8b
    add w19, w19, #1
    cmp w19, #300
    b.lt 2b
    ldr x0, =str_timeout
    bl uart_puts
    b 4f
3:  mov w20, w0
    ldr x0, =str_got
    bl uart_puts
    mov w0, w20
    bl print_dec
    ldr x0, =str_nl
    bl uart_puts
    /* 解析 DHCP offer, 打印分配的 IP */
    bl dhcp_parse
    ldr x0, =str_myip
    bl uart_puts
    ldr x19, =my_ip
    mov w9, #0
5:  ldrb w0, [x19, w9, sxtw]
    bl print_dec
    add w9, w9, #1
    cmp w9, #4
    b.ge 6f
    mov w0, #'.'
    bl uart_putc
    b 5b
6:  ldr x0, =str_nl
    bl uart_puts
4:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

/* tcptest: 发送 TCP SYN (连接 10.0.2.3:53), 轮询收 SYN-ACK */
tcptest:
    stp x29, x30, [sp, #-32]!
    stp x19, x20, [sp, #16]
    mov x29, sp
    /* 复制 tcp_syn_req (66 字节) */
    ldr x0, =net_txbuf
    ldr x1, =tcp_syn_req
    mov w2, #0
1:  ldrb w3, [x1, w2, sxtw]
    strb w3, [x0, w2, sxtw]
    add w2, w2, #1
    cmp w2, #66
    b.lt 1b
    /* 发送 */
    ldr x0, =str_tcp
    bl uart_puts
    mov w0, #66
    bl net_tx
    /* 轮询收包 */
    mov w19, #0
2:  bl net_poll
    cmp w0, #0
    b.ne 3f
    ldr w11, =50000
    mov w8, #0
8:  add w8, w8, #1
    cmp w8, w11
    b.lt 8b
    add w19, w19, #1
    cmp w19, #500
    b.lt 2b
    ldr x0, =str_timeout
    bl uart_puts
    b 4f
3:  mov w20, w0
    /* 先处理 ARP request (回 reply, 继续轮询) */
    bl arp_handle
    cmp w0, #1
    b.eq 2b
    /* 是 SYN-ACK, 解析 server seq + 发 ACK 完成握手 */
    ldr x0, =str_got
    bl uart_puts
    mov w0, w20
    bl print_dec
    ldr x0, =str_nl
    bl uart_puts
    bl tcp_parse
    ldr x0, =str_ack
    bl uart_puts
    bl tcp_ack
    /* 发 HTTP GET */
    ldr x0, =str_http
    bl uart_puts
    bl http_get
    /* 轮询收 HTTP 响应 */
    mov w19, #0
5:  bl net_poll
    cmp w0, #0
    b.ne 6f
    ldr w11, =100000
    mov w8, #0
9:  add w8, w8, #1
    cmp w8, w11
    b.lt 9b
    add w19, w19, #1
    cmp w19, #3000
    b.lt 5b
    ldr x0, =str_timeout
    bl uart_puts
    b 4f
6:  mov w20, w0
    ldr x0, =str_got
    bl uart_puts
    mov w0, w20
    bl print_dec
    ldr x0, =str_nl
    bl uart_puts
    /* 打印 HTTP 响应数据 (net_rxbuf offset 66 起, 最多 120 字节) */
    ldr x19, =net_rxbuf
    add x19, x19, #66
    mov w9, #0
7:  ldrb w0, [x19, w9, sxtw]
    cbz w0, 8f
    bl uart_putc
    add w9, w9, #1
    cmp w9, #120
    b.lt 7b
8:  ldr x0, =str_nl
    bl uart_puts
    /* 继续轮询收更多分片 */
    mov w19, #0
    b 5b
4:  ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

/* wget: HTTP 下载 /download.txt 并保存到扇区 100 */
wget:
    stp x29, x30, [sp, #-48]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x29, sp
    /* TCP 握手: SYN */
    ldr x0, =net_txbuf
    ldr x1, =tcp_syn_req
    mov w2, #0
1:  ldrb w3, [x1, w2, sxtw]
    strb w3, [x0, w2, sxtw]
    add w2, w2, #1
    cmp w2, #66
    b.lt 1b
    ldr x0, =str_tcp
    bl uart_puts
    mov w0, #66
    bl net_tx
    /* 收 SYN-ACK */
    mov w19, #0
2:  bl net_poll
    cmp w0, #0
    b.ne 3f
    ldr w11, =50000
    mov w8, #0
8:  add w8, w8, #1
    cmp w8, w11
    b.lt 8b
    add w19, w19, #1
    cmp w19, #500
    b.lt 2b
    ldr x0, =str_timeout
    bl uart_puts
    b 4f
3:  bl arp_handle
    cmp w0, #1
    b.eq 2b
    bl tcp_parse
    bl tcp_ack
    /* HTTP GET */
    ldr x0, =str_http
    bl uart_puts
    bl http_get
    /* 延时, 让服务器有时间处理 HTTP GET 并回响应 */
    ldr w11, =500000
    mov w8, #0
31: add w8, w8, #1
    cmp w8, w11
    b.lt 31b
    /* 收 HTTP 响应: 累积 body 到 net_txbuf, w22 = 累积偏移 */
    mov w22, #0                    /* 累积偏移 = 0 */
    ldr x20, =net_txbuf            /* 清零累积缓冲区 */
    mov w2, #0
11: strb wzr, [x20, w2, sxtw]
    add w2, w2, #1
    cmp w2, #512
    b.lt 11b
    mov w19, #0
5:  bl net_poll
    cmp w0, #0
    b.ne 6f
    ldr w11, =100000
    mov w8, #0
9:  add w8, w8, #1
    cmp w8, w11
    b.lt 9b
    add w19, w19, #1
    ldr w12, =10000
    cmp w19, w12
    b.lt 5b
    /* 超时: 服务器关闭连接, 写累积的 body 到扇区 100 */
    mov x0, #100
    ldr x1, =net_txbuf
    bl blk_write
    mov w19, w0
    ldr x0, =str_wstat
    bl uart_puts
    mov w0, w19
    bl print_hex8
    ldr x0, =str_nl
    bl uart_puts
    ldr x0, =net_txbuf
    bl uart_puts
    ldr x0, =str_nl
    bl uart_puts
    b 4f
6:  /* 收到包, 检查是否有数据 (纯 ACK = 66 字节无 payload, 跳过) */
    mov w20, w0
    cmp w20, #66
    b.gt 60f
    mov w19, #0                    /* 纯 ACK, 重置延时计数继续轮询 */
    b 5b
60: /* 累积 payload 到 net_txbuf (w22 = 累积偏移) */
    ldr x19, =net_rxbuf
    add x19, x19, #66             /* TCP payload 起始 */
    mov w21, w20
    sub w21, w21, #66             /* payload 长度 */
    /* 第一次 (w22==0): 找 \r\n\r\n 跳过 HTTP 头 */
    cbnz w22, 61f
    mov w9, #0
7:  add x0, x19, w9, sxtw
    ldrb w1, [x0, #0]
    cmp w1, #0x0D
    b.ne 9f
    ldrb w1, [x0, #1]
    cmp w1, #0x0A
    b.ne 9f
    ldrb w1, [x0, #2]
    cmp w1, #0x0D
    b.ne 9f
    ldrb w1, [x0, #3]
    cmp w1, #0x0A
    b.eq 10f
9:  add w9, w9, #1
    cmp w9, #300
    b.lt 7b
    mov w9, #0                    /* 没找到, 整个都是 body */
    b 61f
10: add w9, w9, #4                /* body 偏移 */
    b 62f
61: mov w9, #0                    /* 后续包: 整个 payload 是 body */
62: sub w21, w21, w9              /* 实际 body 长度 */
    cmp w21, #0
    b.le 63f                      /* 无数据, 继续轮询 */
    /* 复制 payload[w9..] 到 net_txbuf[w22] */
    ldr x20, =net_txbuf
    mov w2, w22
12: ldrb w0, [x19, w9, sxtw]
    strb w0, [x20, w2, sxtw]
    add w2, w2, #1
    add w9, w9, #1
    sub w21, w21, #1
    cbnz w21, 12b
    mov w22, w2                   /* 更新累积偏移 */
63: mov w19, #0                   /* 继续轮询收更多分片 */
    b 5b
4:  ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

banner:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    ldr x0, =str_ban1
    bl uart_puts
    ldr x0, =str_ban2
    bl uart_puts
    ldr x0, =str_ban3
    bl uart_puts
    ldr x0, =str_ban4
    bl uart_puts
    ldp x29, x30, [sp], #16
    ret

.section .rodata
str_ban1: .asciz "=================================\r\n"
str_ban2: .asciz "  H E X - O S  2.0  (自研微内核)\r\n"
str_ban3: .asciz "  self-made kernel, NOT Linux\r\n"
str_ban4: .asciz "=================================\r\n输入 help 查看命令。\r\n"
str_vnet:   .asciz "[OK] virtio-net found, MAC = "

/* ============ Shell ============ */
.section .rodata
str_prompt: .asciz "root@hexos# "
str_help1:  .asciz "HEX-OS 命令:\r\n"
str_help2:  .asciz "  help / version / hex <n> / echo <t> / clear\r\n"
str_ver:    .asciz "HexOS 2.0 (self-made aarch64 kernel, not Linux)\r\n"
str_unk:    .asciz ": command not found (输入 help)\r\n"
str_hexuse: .asciz "用法: hex <十进制>\r\n"
str_decs:   .asciz "DEC "
str_hexs:   .asciz " = HEX 0x"
str_bins:   .asciz " = BIN "
str_nl:     .asciz "\r\n"

.section .bss
.align 4
input_buf:  .skip 128
net_base:   .skip 8        /* virtio-net MMIO base 地址 */
.align 12                  /* 4KB 对齐 */
virtq_desc: .skip 8192     /* RX: desc(0-255) avail(256) used(4096) */
.set virtq_avail, virtq_desc + 256
.set virtq_used,  virtq_desc + 4096
net_rxbuf:  .skip 4096     /* 接收缓冲区 */
.align 12
virtq_txdesc: .skip 8192   /* TX: desc(0-255) avail(256) used(4096) */
.set virtq_txavail, virtq_txdesc + 256
.set virtq_txused,  virtq_txdesc + 4096
net_txbuf:  .skip 4096     /* 发送缓冲区 */
rx_last_used: .skip 2      /* RX used ring 上次 idx */
gw_mac:       .skip 6      /* gateway MAC (从 ARP reply 学到的) */
tx_avail_idx: .skip 2      /* TX available ring 当前 idx */
rx_avail_idx: .skip 2      /* RX available ring 当前 idx */
my_ip:        .skip 4      /* 本机 IP (从 DHCP offer 拿到的) */
server_seq:   .skip 4      /* TCP server seq (从 SYN-ACK 学到的) */
.align 12
irq_stack:    .skip 4096   /* IRQ 独立栈 (SP_EL1 用) */
mem_next:     .skip 8      /* 物理页分配器: 下一个可分配地址 */
blk_base:     .skip 8      /* virtio-blk MMIO base */
.align 12
blk_desc:     .skip 8192   /* blk desc(0-255) avail(256) used(4096) */
.set blk_avail, blk_desc + 256
.set blk_used,  blk_desc + 4096
blk_buf:      .skip 4096   /* 块读缓冲 (header+data+status) */
blk_avail_idx: .skip 2     /* blk available ring 当前 idx */
blk_last_used: .skip 2     /* blk used ring 上次 idx */
tick_count:   .skip 8      /* timer tick 计数器 */
lang:         .skip 4      /* 显示语言: 0=en, 1=zh-cn */
cmd_word:     .skip 32     /* 提取的命令词 */

.section .text
shell:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
shell_loop: /* 提示符 */
    ldr x0, =str_prompt
    bl uart_puts
    /* 读一行 */
    ldr x0, =input_buf
    mov x1, #128
    bl uart_gets
    /* 空行跳过 */
    ldr x0, =input_buf
    ldrb w2, [x0]
    cbz w2, 1b

    /* 提取命令词到 cmd_word (最多 24 字节) */
    ldr x0, =input_buf
    ldr x1, =cmd_word
    mov w2, #0
cmd_extract:
    ldrb w3, [x0, x2]
    cmp w3, #' '
    b.eq cmd_extract_done
    cmp w3, #9
    b.eq cmd_extract_done
    cmp w3, #0
    b.eq cmd_extract_done
    cmp w2, #23
    b.ge cmd_extract_done
    strb w3, [x1, x2]
    add x2, x2, #1
    b cmd_extract
cmd_extract_done:
    strb wzr, [x1, x2]

    /* 遍历 1000 条命令注册表 */
    ldr x19, =cmd_table
    ldr x20, =cmd_table_end
cmd_lookup:
    cmp x19, x20
    b.ge cmd_notfound
    ldr x0, [x19]                  /* 命令名字符串 */
    ldr x1, =cmd_word
    bl str_eq
    cbnz w0, cmd_found
    add x19, x19, #17              /* 8(name)+1(cat)+8(handler) */
    b cmd_lookup
cmd_found:
    ldr x21, [x19, #9]             /* handler 指针 */
    ldrb w22, [x19, #8]            /* 分类 ID */
    cbnz x21, cmd_run_core
    /* 占位命令: 显示已注册 + 分类 + 参数 */
    ldr x0, =str_cmd_ok
    bl uart_puts
    ldr x0, =cmd_word
    bl uart_puts
    ldr x0, =str_cmd_cat
    bl uart_puts
    /* 打印分类名 */
    ldr x0, =cat_names
    lsl x1, x22, #3
    ldr x0, [x0, x1]
    bl uart_puts
    ldr x0, =str_cmd_end
    bl uart_puts
    b shell_loop
cmd_run_core:
    blr x21                        /* 调用核心命令, 返回后回 shell */
    b shell_loop
cmd_notfound:
    ldr x0, =input_buf
    bl uart_puts
    ldr x0, =str_unk
    bl uart_puts
    b shell_loop

    /* 未知 */
    ldr x0, =input_buf
    bl uart_puts
    ldr x0, =str_unk
    bl uart_puts
    b shell_loop

do_help:
    ldr x0, =lang
    ldr w1, [x0]
    cbnz w1, 2f
    ldr x0, =help_en
    bl uart_puts
    b shell_loop
2:  ldr x0, =help_zh
    bl uart_puts
    b shell_loop

/* do_lang: lang set zh-cn / lang set en 切换语言 */
do_lang:
    ldr x0, =input_buf
    add x0, x0, #4            /* 跳过 "lang" */
lang_skip:
    ldrb w1, [x0]
    cmp w1, #' '
    b.eq lang_spc
    cmp w1, #0
    b.eq lang_bad
    add x0, x0, #1
    b lang_skip
lang_spc:
    add x0, x0, #1            /* 跳过空格 */
    /* 检查 "set" */
    ldr x1, =str_set
lang_cmp:
    ldrb w2, [x0]
    ldrb w3, [x1]
    cbz w3, lang_arg
    cmp w2, w3
    b.ne lang_bad
    add x0, x0, #1
    add x1, x1, #1
    b lang_cmp
lang_arg:
    /* 跳过空格 */
    ldrb w2, [x0]
    cmp w2, #' '
    b.ne lang_chk
    add x0, x0, #1
    b lang_arg
lang_chk:
    /* 检查 "zh-cn" 或 "en" */
    ldrb w2, [x0]
    cmp w2, #'z'
    b.eq lang_zh
    cmp w2, #'e'
    b.eq lang_en
    b lang_bad
lang_zh:
    ldr x1, =lang
    mov w2, #1
    str w2, [x1]
    ldr x0, =str_langzh
    bl uart_puts
    b shell_loop
lang_en:
    ldr x1, =lang
    str wzr, [x1]
    ldr x0, =str_langen
    bl uart_puts
    b shell_loop
lang_bad:
    ldr x0, =str_langusage
    bl uart_puts
    b shell_loop

do_version:
    ldr x0, =str_ver
    bl uart_puts
    b shell_loop

do_clear:
    mov w0, #0x1B
    bl uart_putc
    mov w0, #'['
    bl uart_putc
    mov w0, #'2'
    bl uart_putc
    mov w0, #'J'
    bl uart_putc
    mov w0, #0x1B
    bl uart_putc
    mov w0, #'['
    bl uart_putc
    mov w0, #'H'
    bl uart_putc
    b shell_loop

do_hex:
    /* 解析 hex 后的数字 */
    ldr x1, =input_buf
    add x1, x1, #3       /* 跳过 "hex" */
    /* 跳过空格 */
2:  ldrb w2, [x1]
    cmp w2, #' '
    b.ne 3f
    add x1, x1, #1
    b 2b
3:  /* 解析十进制 */
    mov w20, #0          /* 值 */
4:  ldrb w2, [x1]
    cmp w2, #'0'
    b.lt 5f
    cmp w2, #'9'
    b.gt 5f
    sub w2, w2, #'0'
    /* v = v*10 + d */
    mov w3, #10
    mul w20, w20, w3
    add w20, w20, w2
    add x1, x1, #1
    b 4b
5:  /* 输出 */
    ldr x0, =str_decs
    bl uart_puts
    mov w0, w20
    bl print_dec
    ldr x0, =str_hexs
    bl uart_puts
    mov w0, w20
    bl print_hex8
    ldr x0, =str_bins
    bl uart_puts
    /* 二进制 8 位 */
    mov w21, #7
6:  lsr w0, w20, w21
    and w0, w0, #1
    add w0, w0, #'0'
    bl uart_putc
    subs w21, w21, #1
    b.ge 6b
    ldr x0, =str_nl
    bl uart_puts
    b shell_loop

do_echo:
    /* 输出 echo 后的文本 (x19 保存指针, uart_putc 会破坏 x1) */
    stp x19, x30, [sp, #-16]!
    ldr x19, =input_buf
    add x19, x19, #4     /* 跳过 "echo" */
echo_spc:
    ldrb w2, [x19]
    cmp w2, #' '
    b.ne echo_out
    add x19, x19, #1
    b echo_spc
echo_out:
    ldrb w0, [x19]
    cbz w0, echo_done
    bl uart_putc
    add x19, x19, #1
    b echo_out
echo_done:
    ldr x0, =str_nl
    bl uart_puts
    ldp x19, x30, [sp], #16
    b shell_loop

do_nettest:
    bl nettest
    b shell_loop

do_pingtest:
    bl pingtest
    b shell_loop

do_dhcptest:
    bl dhcptest
    b shell_loop

do_tcptest:
    bl tcptest
    b shell_loop

do_malloc:
    /* 分配 1 页 (4KB) */
    mov x0, #1
    bl page_alloc
    mov x19, x0
    ldr x0, =str_malloc
    bl uart_puts
    mov x0, x19
    bl print_hex8
    ldr x0, =str_nl
    bl uart_puts
    /* 写数据 */
    ldr x0, =0xDEADBEEF
    str x0, [x19]
    /* 读回验证 (存 callee-saved 避免被 uart_puts 破坏) */
    ldr x0, [x19]
    mov x19, x0
    ldr x0, =str_wrote
    bl uart_puts
    mov x0, x19
    bl print_hex8
    ldr x0, =str_nl
    bl uart_puts
    /* 剩余页数 */
    bl page_free_count
    mov w19, w0
    ldr x0, =str_free
    bl uart_puts
    mov w0, w19
    bl print_dec
    ldr x0, =str_nl
    bl uart_puts
    b shell_loop

do_mmu:
    bl mmu_init
    ldr x0, =str_mmu_ok
    bl uart_puts
    b shell_loop

do_blk:
    /* 读扇区 0 */
    mov x0, #0
    bl blk_read
    mov w19, w0
    ldr x0, =str_blkstat
    bl uart_puts
    mov w0, w19
    bl print_hex8
    ldr x0, =str_nl
    bl uart_puts
    /* 读扇区 1 */
    mov x0, #1
    bl blk_read
    mov w19, w0
    ldr x0, =str_blkstat2
    bl uart_puts
    mov w0, w19
    bl print_hex8
    ldr x0, =str_nl
    bl uart_puts
    /* 读扇区 2 */
    mov x0, #2
    bl blk_read
    mov w19, w0
    ldr x0, =str_blkstat3
    bl uart_puts
    mov w0, w19
    bl print_hex8
    ldr x0, =str_nl
    bl uart_puts
    /* 打印扇区 2 前 20 字节 */
    ldr x19, =blk_buf
    add x19, x19, #16
    mov w9, #0
3:  ldrb w0, [x19, w9, sxtw]
    bl uart_putc
    add w9, w9, #1
    cmp w9, #20
    b.lt 3b
    ldr x0, =str_nl
    bl uart_puts
    b shell_loop

do_writetest:
    /* 填 512 字节 'W' 到 net_txbuf */
    ldr x1, =net_txbuf
    mov w2, #0
3:  mov w3, #'W'
    strb w3, [x1, w2, sxtw]
    add w2, w2, #1
    cmp w2, #512
    b.lt 3b
    /* 写扇区 5 */
    mov x0, #5
    ldr x1, =net_txbuf
    bl blk_write
    mov w19, w0
    ldr x0, =str_wstat
    bl uart_puts
    mov w0, w19
    bl print_hex8
    ldr x0, =str_nl
    bl uart_puts
    /* 读回验证 */
    mov x0, #5
    bl blk_read
    /* 打印前 10 字节 */
    ldr x19, =blk_buf
    add x19, x19, #16
    mov w9, #0
2:  ldrb w0, [x19, w9, sxtw]
    bl uart_putc
    add w9, w9, #1
    cmp w9, #10
    b.lt 2b
    ldr x0, =str_nl
    bl uart_puts
    b shell_loop

do_wget:
    bl wget
    b shell_loop

/* elf_load: 从扇区 200 读 ELF, 加载段到内存, 跳转入口 */
elf_load:
    stp x29, x30, [sp, #-48]!
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x29, sp
    /* 读扇区 200 */
    mov x0, #200
    bl blk_read
    /* 验证 magic: blk_buf+16 = 7F 'E' 'L' 'F' */
    ldr x19, =blk_buf
    add x19, x19, #16
    ldrb w0, [x19, #0]
    cmp w0, #0x7F
    b.ne elf_bad
    ldrb w0, [x19, #1]
    cmp w0, #'E'
    b.ne elf_bad
    ldrb w0, [x19, #2]
    cmp w0, #'L'
    b.ne elf_bad
    ldrb w0, [x19, #3]
    cmp w0, #'F'
    b.ne elf_bad
    /* e_entry (offset 24, 8字节) */
    ldr x20, [x19, #24]
    /* e_phoff (offset 32, 8字节) */
    ldr x21, [x19, #32]
    add x21, x21, x19            /* ph 基址 = blk_buf+16 + phoff */
    /* e_phnum (offset 56, 2字节) */
    ldrh w22, [x19, #56]
    /* 遍历 program headers */
elf_ph:
    ldr w0, [x21, #0]            /* p_type */
    cmp w0, #1                   /* PT_LOAD */
    b.ne elf_next
    ldr x0, [x21, #8]            /* p_offset */
    ldr x1, [x21, #16]           /* p_vaddr */
    ldr x2, [x21, #32]           /* p_filesz */
    /* 复制 p_filesz 字节: 源=blk_buf+16+p_offset, 目标=p_vaddr */
    add x3, x19, x0
    mov x4, x1
    mov x5, #0
elf_copy:
    ldrb w6, [x3, x5]
    strb w6, [x4, x5]
    add x5, x5, #1
    cmp x5, x2
    b.lt elf_copy
elf_next:
    add x21, x21, #56            /* 下一个 ph */
    sub w22, w22, #1
    cbnz w22, elf_ph
    /* 跳转入口 */
    ldr x0, =str_run
    bl uart_puts
    br x20
elf_bad:
    ldr x0, =str_badelf
    bl uart_puts
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

do_run:
    bl elf_load
    b shell_loop

do_ls:
    /* 解析选项: -a (bit0), -l (bit1); 支持 "ls -a -l" / "ls -al" */
    ldr x0, =input_buf
    add x0, x0, #2                /* 跳过 "ls" */
    mov w19, #0                   /* flags */
do_ls_opt:
    ldrb w1, [x0]
    cmp w1, #' '
    b.eq do_ls_spc
    cmp w1, #0
    b.eq do_ls_run
    cmp w1, #'-'
    b.ne do_ls_run
    add x0, x0, #1                /* 跳过 '-' */
do_ls_ch:
    ldrb w1, [x0]
    cmp w1, #'a'
    b.eq do_ls_a
    cmp w1, #'l'
    b.eq do_ls_l
    cmp w1, #0
    b.eq do_ls_run
    cmp w1, #' '
    b.eq do_ls_opt
    add x0, x0, #1
    b do_ls_ch
do_ls_a:
    orr w19, w19, #1
    add x0, x0, #1
    b do_ls_ch
do_ls_l:
    orr w19, w19, #2
    add x0, x0, #1
    b do_ls_ch
do_ls_spc:
    add x0, x0, #1
    b do_ls_opt
do_ls_run:
    mov x0, x19
    bl fs_ls
    b shell_loop

do_cat:
    /* 文件名: input_buf + 4 跳过 "cat " 后跳过空格 */
    ldr x0, =input_buf
    add x0, x0, #3
3:  ldrb w1, [x0]
    cmp w1, #' '
    b.ne 4f
    add x0, x0, #1
    b 3b
4:  bl fs_cat
    b shell_loop

/* ============ 电源管理 (PSCI / QEMU System Reset) ============
 * QEMU virt 平台的 PSCI 通过 HVC 陷入 EL3 (QEMU 提供 PSCI 实现):
 *   PSCI_SYSTEM_OFF = 0x84000008  -> 退出 QEMU (关机)
 *   PSCI_SYSTEM_RESET = 0x84000009 -> 重启 QEMU
 * x0 = 功能号, hvc #0
 */
do_poweroff:
    ldr x0, =str_poweroff
    bl uart_puts
    ldr x0, =0x84000008         /* PSCI_SYSTEM_OFF */
    hvc #0
    /* 若 PSCI 不可用, 退化为 wfi 等待 */
1:  wfi
    b shell_loop

do_halt:
    ldr x0, =str_halted
    bl uart_puts
    b halt

do_reboot:
    ldr x0, =str_reboot
    bl uart_puts
    ldr x0, =0x84000009         /* PSCI_SYSTEM_RESET */
    hvc #0
    b halt

.section .rodata
cmd_help:    .asciz "help"
cmd_lang:    .asciz "lang"
cmd_version: .asciz "version"
cmd_clear:   .asciz "clear"
cmd_hex:     .asciz "hex"
cmd_echo:    .asciz "echo"
cmd_nettest: .asciz "nettest"
cmd_pingtest: .asciz "pingtest"
cmd_dhcptest: .asciz "dhcptest"
cmd_tcptest: .asciz "tcptest"
cmd_malloc:  .asciz "malloc"
cmd_mmu:     .asciz "mmu"
cmd_blk:     .asciz "blk"
cmd_writetest: .asciz "writetest"
cmd_wget:    .asciz "wget"
cmd_run:     .asciz "run"
cmd_ls:      .asciz "ls"
cmd_cat:     .asciz "cat"

.section .rodata

.section .rodata

.section .rodata

.section .rodata

.section .rodata

.section .rodata

.section .rodata
arp_req:
    .byte 0,0,0,0,0,0,0,0,0,0,0,0      /* VIRTIO_NET_HDR (12字节, 全0) */
    .byte 0xff,0xff,0xff,0xff,0xff,0xff
    .byte 0x52,0x54,0x00,0x12,0x34,0x56
    .byte 0x08,0x06
    .byte 0x00,0x01
    .byte 0x08,0x00
    .byte 0x06
    .byte 0x04
    .byte 0x00,0x01
    .byte 0x52,0x54,0x00,0x12,0x34,0x56
    .byte 0x0a,0x00,0x02,0x0f
    .byte 0x00,0x00,0x00,0x00,0x00,0x00
    .byte 0x0a,0x00,0x02,0x02
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0  /* padding 到 60 */
ping_req:
    .byte 0,0,0,0,0,0,0,0,0,0,0,0          /* HDR 12 */
    .byte 0x52,0x55,0x0A,0x00,0x02,0x02      /* 目标 MAC gateway */
    .byte 0x52,0x54,0x00,0x12,0x34,0x56      /* 源 MAC 本机 */
    .byte 0x08,0x00                          /* 类型 IPv4 */
    .byte 0x45,0x00,0x00,0x3C,0x00,0x01,0x00,0x00,0x40,0x01,0x62,0xB0,0x0A,0x00,0x02,0x0F,0x0A,0x00,0x02,0x02
    .byte 0x08,0x00,0xF7,0xFD,0x00,0x01,0x00,0x01  /* ICMP 8 */
    .byte 0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0,0  /* payload 32 */
/* DHCP discover 总长 298 */
dhcp_req:
    .byte 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    .byte 0xFF,0xFF,0xFF,0xFF,0xFF,0xFF,0x52,0x54,0x00,0x12,0x34,0x56
    .byte 0x08,0x00,0x45,0x00,0x01,0x10,0x00,0x01,0x00,0x00,0x40,0x11
    .byte 0x79,0xDD,0x00,0x00,0x00,0x00,0xFF,0xFF,0xFF,0xFF,0x00,0x44
    .byte 0x00,0x43,0x00,0xFC,0x64,0x2E,0x01,0x01,0x06,0x00,0xDE,0xAD
    .byte 0xBE,0xEF,0x00,0x00,0x80,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    .byte 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x52,0x54
    .byte 0x00,0x12,0x34,0x56,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    .byte 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    .byte 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    .byte 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    .byte 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    .byte 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    .byte 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    .byte 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    .byte 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    .byte 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    .byte 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    .byte 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    .byte 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    .byte 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    .byte 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    .byte 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    .byte 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    .byte 0x00,0x00,0x63,0x82,0x53,0x63,0x35,0x01,0x01,0xFF

/* SYN 目标 10.0.2.2:8080 总长 66 */
tcp_syn_req:
    .byte 0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00,0x00
    .byte 0x52,0x55,0x0A,0x00,0x02,0x02,0x52,0x54,0x00,0x12,0x34,0x56
    .byte 0x08,0x00,0x45,0x00,0x00,0x28,0x00,0x01,0x00,0x00,0x40,0x06
    .byte 0x62,0xBF,0x0A,0x00,0x02,0x0F,0x0A,0x00,0x02,0x02,0x30,0x39
    .byte 0x1F,0x90,0x00,0x00,0x00,0x01,0x00,0x00,0x00,0x00,0x50,0x02
    .byte 0xFF,0xFF,0x48,0x08,0x00,0x00

.section .rodata

.section .rodata

.section .rodata

.section .rodata

.section .rodata

.section .rodata
str_gwmac: .asciz "[NET] gateway MAC = "

.section .rodata
str_ping: .asciz "[NET] 发送 ICMP ping...\r\n"

.section .rodata
str_dhcp: .asciz "[NET] 发送 DHCP discover...\r\n"

.section .rodata
str_myip: .asciz "[NET] 分配的 IP = "

.section .rodata
str_tcp: .asciz "[NET] 发送 TCP SYN...\r\n"

.section .rodata
mac_const: .byte 0x52,0x54,0x00,0x12,0x34,0x56

.section .rodata

.section .rodata
str_ack: .asciz "[NET] 发送 TCP ACK...\r\n"

.section .rodata
str_http: .asciz "[NET] 发送 HTTP GET...\r\n"

.section .rodata
str_irq_ok: .asciz "[OK] IRQ + generic timer -> 0x05\r\n"

.section .rodata

.section .rodata

.section .rodata

.section .rodata
str_sync: .asciz "[SYNC] esr = "

.section .rodata

.section .rodata
str_mmu_ok: .asciz "[MMU] 页表已设置, MMU 已使能\r\n"

.section .rodata
str_noblk:  .asciz "[WARN] no virtio-blk found\r\n"
str_blk_ok: .asciz "[OK] virtio-blk found -> 0x06\r\n"

.section .rodata
str_nofile: .asciz "[FS] 文件不存在\r\n"

.section .rodata

.section .rodata

.section .rodata

.section .rodata

.section .rodata

.section .rodata

.section .rodata


.section .rodata
str_tx:       .asciz "[NET] 发送 ARP request...\r\n"
str_timeout:  .asciz "[NET] 超时, 未收到回复\r\n"
str_got:      .asciz "[NET] 收到包, 长度 = "
str_malloc:   .asciz "[MEM] 分配地址 = "
str_wrote:    .asciz "[MEM] 读写验证 = "
str_free:     .asciz "[MEM] 剩余页数 = "
str_blkstat:  .asciz "[BLK] status = "
str_blkstat2: .asciz "[BLK] 扇区1 status = "
str_blkstat3: .asciz "[BLK] 扇区2 status = "

.section .rodata
str_nonet:      .asciz "[WARN] no virtio-net found\r\n"
str_feat:       .asciz "[DBG] features = "
str_stat:       .asciz "[DBG] status = "
str_dbg:        .asciz "[DBG] rx: "
str_irq:        .asciz "[DBG] IRQ status = "
str_usedflags:  .asciz "[DBG] used flags = "
str_usedidx:    .asciz "[DBG] used idx = "
str_availflags: .asciz "[DBG] avail flags = "
str_availidx:   .asciz "[DBG] avail idx = "
str_availring:  .asciz "[DBG] avail ring0 = "
str_txdesc:     .asciz "[DBG] txdesc = "
str_rxdesc:     .asciz "[DBG] rxdesc = "
str_txused:     .asciz "[DBG] TX used idx = "
str_rxused:     .asciz "[DBG] RX used idx = "

.section .rodata
str_wstat: .asciz "[BLK] write status = "

.section .rodata
str_seq: .asciz "[NET] server_seq = "

.section .rodata
str_csum: .asciz "[DBG] TCP csum = "

.section .rodata
str_run:    .asciz "[RUN] 跳转到用户程序入口...\r\n"
str_badelf: .asciz "[RUN] 不是有效的 ELF 文件\r\n"

.section .rodata
str_far: .asciz " far = "

.section .rodata
str_set:      .asciz "set"
str_langzh:   .asciz "[LANG] 已切换到中文\r\n"
str_langen:   .asciz "[LANG] switched to English\r\n"
str_langusage: .asciz "[LANG] 用法: lang set zh-cn | lang set en\r\n"

/* 1000 条指令的 help 文本 (英文+中文), 由 gen_help.py 生成 */
.include "helpdata.inc"

.section .rodata
str_ls_perm:   .asciz "-rw-r--r-- "
str_ls_dot:    .asciz ".\r\n"
str_ls_dotdot: .asciz "..\r\n"
str_ls_dot_l:  .asciz "drwxr-xr-x 0 .\r\n"
str_ls_dotdot_l: .asciz "drwxr-xr-x 0 ..\r\n"

.section .rodata
cmd_poweroff: .asciz "poweroff"
cmd_shutdown: .asciz "shutdown"
cmd_halt:     .asciz "halt"
cmd_reboot:   .asciz "reboot"
str_poweroff: .asciz "[PWR] 系统正在关机...\r\n"
str_halted:   .asciz "[PWR] CPU 已停止 (wfi)\r\n"
str_reboot:   .asciz "[PWR] 系统正在重启...\r\n"

/* 分类名表 (按 cmd_table 的 cat ID 顺序) */
.section .rodata
.align 3
str_cmd_ok:  .asciz "[CMD] "
str_cmd_cat: .asciz " [category: "
str_cmd_end: .asciz "]"
cat_names:
    .quad cat_SYSTEM
    .quad cat_FILESYS
    .quad cat_NETWORK
    .quad cat_PROCESS
    .quad cat_MEMORY
    .quad cat_STORAGE
    .quad cat_SECURITY
    .quad cat_UTILITY
    .quad cat_DEVEL
    .quad cat_LIBRARY
cat_SYSTEM:   .asciz "SYSTEM"
cat_FILESYS:  .asciz "FILESYS"
cat_NETWORK:  .asciz "NETWORK"
cat_PROCESS:  .asciz "PROCESS"
cat_MEMORY:   .asciz "MEMORY"
cat_STORAGE:  .asciz "STORAGE"
cat_SECURITY: .asciz "SECURITY"
cat_UTILITY:  .asciz "UTILITY"
cat_DEVEL:    .asciz "DEVEL"
cat_LIBRARY:  .asciz "LIBRARY"

/* 1000 条命令注册表 + 名称字符串 */
.include "cmdtable.inc"
