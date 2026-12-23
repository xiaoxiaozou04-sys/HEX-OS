# HEX-OS — 自研操作系统（纯 aarch64 汇编）

从零用纯 aarch64 汇编编写、取代 Linux 的自研操作系统。无 C/C++、无第三方库，每阶段都在 QEMU virt 平台实测可跑。

内核约 16KB 纯机器码，实现了完整的最小 OS 能力栈。

## 已实现能力

| 模块 | 状态 | 说明 |
|---|---|---|
| UART 驱动 | ✅ | PL011 串口输出 |
| 中断处理 | ✅ | 异常向量表 + GICv2 + generic timer (PPI 30) |
| 内存管理 | ✅ | 页分配器 + MMU 页表 (1GB 段 identity mapping) |
| 网络栈 | ✅ | virtio-net + 以太网 + ARP + IPv4 + ICMP + UDP + TCP + DHCP |
| 应用层 | ✅ | HTTP GET、wget 下载文件 |
| 块设备 | ✅ | virtio-blk 读/写扇区 |
| 文件系统 | ✅ | 极简 HEXFS (ls / cat) |
| 用户程序 | ✅ | ELF 加载器 + 跳转执行 |

## 目录结构

```
HexOS/
├── kernel/
│   ├── kernel.S      # 内核源码（纯 aarch64 汇编）
│   ├── linker.ld     # 链接脚本
│   ├── Makefile      # 构建 + QEMU 运行
│   └── disk.img      # 磁盘镜像 (HEXFS + 3 测试文件 + ELF 用户程序)
└── user/
    ├── user.S        # 用户程序源码（汇编，直接写 UART）
    └── user-mini.elf # 精简 ELF 二进制（写入磁盘扇区 200）
```

## 构建与运行

依赖：`aarch64-linux-gnu-gcc/as/ld` + `qemu-system-aarch64`

```sh
cd kernel
make            # 编译 kernel.S -> kernel.bin
make run        # QEMU 启动（virt 平台, cortex-a57, 256MB）
```

## Shell 命令

```
help / version / clear / hex / echo       # 基础
malloc / mmu                             # 内存管理
nettest / pingtest / dhcptest / tcptest   # 网络（ARP/ICMP/DHCP/TCP+HTTP）
blk / ls / cat                           # 块设备 + 文件系统
wget                                     # HTTP 下载到扇区 100
run                                      # 加载 ELF 并跳转执行用户程序
```

## 运行示例

```
root@hexos# ls
hello.txt 30
second.txt 27
num.txt 12

root@hexos# cat hello.txt
Hello from HEX-OS filesystem!

root@hexos# run
[RUN] 跳转到用户程序入口...
Hello from HEX-OS user program!
```

## 踩坑档案

开发过程中的关键坑（virtio ring 布局、wN/xN 寄存器别名、GAS 数字标签遮蔽等）记录在 `fatfish-memory.md`。
