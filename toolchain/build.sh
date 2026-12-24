#!/bin/sh
# HEX-OS 用户程序构建脚本 (Clang 18, 裸机 aarch64)
# 用法:
#   ./toolchain/build.sh examples/hello.c      -> examples/hello.elf / .bin
#   ./toolchain/build.sh examples/hello.cpp    -> C++
#   ./toolchain/build.sh --install <sector> <file.bin>  写入 disk.img 扇区
set -e
TEXT=0x40080000
case "$1" in
--install)
    SEC=$2; SRC=$3
    python3 - "$SEC" "$SRC" << 'PY'
import sys
sec, src = int(sys.argv[1]), sys.argv[2]
img = "kernel/disk.img"
d = bytearray(open(img, "rb").read())
b = open(src, "rb").read()
if len(b) > 512:
    print(f"警告: {len(b)} > 512 字节, 截断到 512"); b = b[:512]
d[sec*512:sec*512+len(b)] = b
open(img, "wb").write(d)
print(f"[INSTALL] {src} -> {img} 扇区 {sec} ({len(b)} 字节)")
PY
    exit 0
    ;;
esac
SRC="$1"
BASE=$(basename "$SRC")
NAME=${BASE%.*}
EXT=${BASE##*.}
OUT="$(dirname "$SRC")/$NAME"
case "$EXT" in
c)
    clang-18 --target=aarch64-none-elf -ffreestanding -nostdlib -nostdinc \
        -O2 -fno-stack-protector -c \
        "$SRC" -o "$OUT.o"
    aarch64-linux-gnu-ld -Ttext=$TEXT -o "$OUT.elf" "$OUT.o" ;;
cpp|cc|cxx)
    clang++-18 --target=aarch64-none-elf -ffreestanding -nostdlib -nostdinc \
        -O2 -fno-stack-protector -fno-exceptions -fno-rtti -c \
        "$SRC" -o "$OUT.o"
    aarch64-linux-gnu-ld -Ttext=$TEXT -o "$OUT.elf" "$OUT.o" ;;
rs)
    echo "[HEX-OS] Rust 需 rustc + aarch64-unknown-none 目标 (见 toolchain/README.md)"
    exit 1 ;;
py)
    echo "[HEX-OS] Python 需 MicroPython 交叉编译 (见 toolchain/README.md)"
    exit 1 ;;
*)
    echo "支持: .c / .cpp / .rs / .py"; exit 1 ;;
esac
aarch64-linux-gnu-objcopy -O binary "$OUT.elf" "$OUT.bin"
echo "[BUILD] $OUT.elf -> $OUT.bin ($(stat -c%s "$OUT.bin") 字节, 入口 $TEXT)"
