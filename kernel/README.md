# HEX-OS 2.0 自研微内核

**纯 aarch64 汇编编写 · 纯十六进制机器码 · 非 Linux · 非 C**

## 是什么

一个从零手写的 aarch64 裸机微内核，运行在 QEMU `virt` 平台，
不依赖 Linux 内核、不依赖任何操作系统、不用 C/C++。

- 启动：汇编 `_start` 设栈、清 BSS、进主循环
- 驱动：PL011 UART（串口）自写驱动（MMIO）
- Shell：自写命令行（help / version / hex / echo / clear）
- 产物：`kernel.bin` = 2150 字节纯机器码

## 文件

| 文件 | 说明 |
|---|---|
| `kernel.S` | 内核全部源码（汇编） |
| `linker.ld` | 链接脚本（加载地址 0x40080000） |
| `Makefile` | 一键编译/运行 |
| `kernel.bin` | 纯十六进制机器码（最终产物） |

## 编译

```sh
make          # 生成 kernel.bin
make run      # QEMU 直接启动
make hexdump  # 查看机器码
```

## 启动效果

```
Hello CodeWorld
HexOS Copyright (c) 2026 DSH. All rights reserved.
[INIT] boot sequence started
[OK] PL011 UART driver -> 0x01
[OK] stack & BSS -> 0x02
[OK] shell parser -> 0x03
[OK] MMIO bus -> 0x04
[INIT] all systems nominal
=================================
  H E X - O S  2.0  (自研微内核)
  self-made kernel, NOT Linux
=================================
root@hexos# hex 255
DEC 255 = HEX 0x000000FF = BIN 11111111
```

## 命令

`help` `version` `hex <十进制>` `echo <文本>` `clear`

## 技术边界（诚实说明）

当前这版是「非 Linux 内核 + 几 KB」的完整实现，但以下需求**物理上做不到**
（不是偷懒，是工程约束）：

- **联网 / curl**：自研内核没有网络栈。要支持需手写 virtio-net 驱动 +
  TCP/IP 协议栈（约数万行代码），是独立的大工程。
- **跑 Linux/UNIX 二进制**：二进制兼容 = 实现 Linux 系统调用 ABI
  （几百个 syscall + ELF 加载器），等于重新写一个 Linux 内核，
  与「非 Linux」目标矛盾。

如果这两条是硬需求，唯一现实路线是：内核层用 Linux 内核（能跑二进制、
有网络栈），用户态完全自制——但那就不再是「非 Linux 内核」了。
