# HEX-OS — A Self-Made Operating System (Pure AArch64 Assembly)

A self-made operating system written from scratch in pure AArch64 assembly, designed to replace Linux. No C/C++, no third-party libraries — every stage is tested and runnable on the QEMU virt platform.

The kernel is ~106KB of pure machine code, implementing a complete minimal OS capability stack.

> 中文说明见文末 / Chinese description at the bottom.

## Features

| Module | Status | Description |
|---|---|---|
| UART Driver | ✅ | PL011 serial output |
| Interrupt Handling | ✅ | Exception vector table + GICv2 + generic timer (PPI 30) |
| Memory Management | ✅ | Page allocator + MMU page tables (1GB identity mapping) |
| Network Stack | ✅ | virtio-net + Ethernet + ARP + IPv4 + ICMP + UDP + TCP + DHCP |
| Application Layer | ✅ | HTTP GET, `wget` file download |
| Block Device | ✅ | virtio-blk sector read/write |
| Filesystem | ✅ | Minimal HEXFS (`ls` / `cat`) |
| User Programs | ✅ | ELF loader + jump execution |
| Command Set | ✅ | 1000 commands, 10 categories |
| i18n | ✅ | English (default) + Chinese (`lang set zh-cn`) |

## Directory Structure

```
HexOS/
├── kernel/
│   ├── kernel.S      # Kernel source (pure AArch64 assembly)
│   ├── linker.ld     # Linker script
│   ├── Makefile      # Build + QEMU run
│   ├── gen_help.py   # Generates the 1000-command help data
│   ├── helpdata.inc  # Generated command database (EN + ZH)
│   └── disk.img      # Disk image (HEXFS + 3 test files + ELF user program)
└── user/
    ├── user.S        # User program source (assembly, writes to UART)
    └── user-mini.elf # Minimal ELF binary (stored in disk sector 200)
```

## Build & Run

Dependencies: `aarch64-linux-gnu-gcc/as/ld` + `qemu-system-aarch64`

```sh
cd kernel
make            # compile kernel.S -> kernel.bin
make run        # launch in QEMU (virt, cortex-a57, 256MB)
```

## Shell Commands (1000 total)

Core commands actually implemented:

```
help / version / clear / hex / echo       # basics
lang set zh-cn | en                       # switch language
malloc / mmu                              # memory management
nettest / pingtest / dhcptest / tcptest   # networking (ARP/ICMP/DHCP/TCP+HTTP)
blk / ls / cat                            # block device + filesystem
wget                                      # HTTP download to sector 100
run                                       # load ELF and jump to user program
```

The `help` command lists all 1000 commands across 10 categories (SYSTEM, FILESYS, NETWORK, PROCESS, MEMORY, STORAGE, SECURITY, UTILITY, DEVEL, LIBRARY). English is the default; type `lang set zh-cn` to switch to Chinese.

## Language Switching

```
root@hexos# help                      # English (default)
HEX-OS command list (1000 commands)
[NETWORK] Network
  ping {ipv4}      send ICMP echo request
  wget {url}       download file via HTTP
...

root@hexos# lang set zh-cn
[LANG] 已切换到中文
root@hexos# help
HEX-OS 命令列表（1000 条命令）
[NETWORK] 网络
  ping {ipv4}      向目标网站发送请求
  wget {url}       通过 HTTP 下载文件
...
```

## Example

```
root@hexos# ls
hello.txt 30
second.txt 27
num.txt 12

root@hexos# cat hello.txt
Hello from HEX-OS filesystem!

root@hexos# run
[RUN] jumping to user program entry...
Hello from HEX-OS user program!
```

## Development Notes

Key pitfalls encountered during development (virtio ring layout, wN/xN register aliasing, GAS numeric-label shadowing, etc.) are documented in `fatfish-memory.md`.

---

## HEX-OS — 自研操作系统（纯 aarch64 汇编）

从零用纯 aarch64 汇编编写、取代 Linux 的自研操作系统。无 C/C++、无第三方库，每阶段都在 QEMU virt 平台实测可跑。内核约 106KB 纯机器码。

**已实现**：UART 驱动、中断处理（GICv2 + timer）、内存管理（页分配器 + MMU）、网络栈（virtio-net + TCP/IP + DHCP）、应用层（HTTP/wget）、块设备（virtio-blk 读写）、文件系统（HEXFS ls/cat）、用户程序（ELF 加载执行）、1000 条指令（10 类）、中英双语。

**构建**：`cd kernel && make && make run`（需 aarch64-linux-gnu 工具链 + qemu-system-aarch64）。

**切换语言**：默认英文，`lang set zh-cn` 切中文，`lang set en` 切回英文。
