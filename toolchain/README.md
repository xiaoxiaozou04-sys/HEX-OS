# HEX-OS 工具链 (C / C++ / Rust / Python)

HEX-OS 内核 100% 纯 aarch64 汇编，**用户程序**支持多语言交叉编译成裸机 ELF 二进制，由内核 `run` 命令加载执行。

## 已就绪：Clang 18

```sh
clang-18 --version    # Ubuntu clang version 18.1.3, Target: aarch64-unknown-linux-gnu
```

### 编译 C / C++ 用户程序

```sh
sh toolchain/build.sh examples/hello.c      # -> examples/hello.elf + hello.bin
sh toolchain/build.sh examples/hello.cpp    # -> examples/hello.elf + hello.bin
sh toolchain/build.sh --install 200 examples/hello.bin   # 写入 disk.img 扇区 200
```

编译参数：`--target=aarch64-none-elf -ffreestanding -nostdlib -nostdinc -O2 -fno-stack-protector`，
再用 `aarch64-linux-gnu-ld -Ttext=0x40080000` 链接，`objcopy -O binary` 输出纯二进制。

用户程序入口是 `_start`，直接访问 MMIO（UART_DR @ 0x09000000, UART_FR @ 0x09000018），无 libc。

## Rust（待安装目标）

```sh
rustup target add aarch64-unknown-none
# 或 apt install rustc (需配合 #![no_std] #![no_main])
```

```rust
#![no_std]
#![no_main]
#[no_mangle]
pub extern "C" fn _start() -> ! {
    let uart = 0x09000000 as *mut u8;
    for b in b"Hello from Rust!\r\n" { unsafe { uart.write_volatile(*b); } }
    loop {}
}
```

## Python（MicroPython 交叉编译）

Python 需要 MicroPython 固件交叉编译到 aarch64，或把解释器作为用户 ELF 加载：

```sh
git clone https://github.com/micropython/micropython
cd micropython/ports/unix && make CROSS_COMPILE=aarch64-linux-gnu- VARIANT=minimal
```

## 为什么内核不用 C

用户偏好：内核本身保持纯十六进制 + 纯汇编，不引入 C/C++。C/C++/Rust/Python 仅用于**用户程序**与**构建工具**。
