# HEX-OS 2.0 自研微内核 Makefile
AS      = aarch64-linux-gnu-as
LD      = aarch64-linux-gnu-ld
OBJCOPY = aarch64-linux-gnu-objcopy
QEMU    = qemu-system-aarch64

all: kernel.bin

kernel.o: kernel.S
	$(AS) -o kernel.o kernel.S

kernel.elf: kernel.o linker.ld
	$(LD) -T linker.ld -o kernel.elf kernel.o

kernel.bin: kernel.elf
	$(OBJCOPY) -O binary kernel.elf kernel.bin

# 生成纯十六进制文本
kernel.hex: kernel.bin
	xxd -p kernel.bin | tr -d '\n' > kernel.hex

run: kernel.bin
	$(QEMU) -M virt,gic-version=2 -cpu cortex-a57 -m 256 -kernel kernel.bin -nographic -no-reboot -netdev user,id=n0 -device virtio-net-device,netdev=n0

hexdump: kernel.bin
	od -A x -t x1z kernel.bin

clean:
	rm -f kernel.o kernel.elf kernel.bin kernel.hex

.PHONY: all run clean hexdump
