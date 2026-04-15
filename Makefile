# MyOS Makefile
# Builds a two-stage bootloader and kernel for x86 32-bit

# Toolchain
CC = gcc
LD = ld
NASM = nasm
OBJCOPY = objcopy

# Directories
BOOT_DIR = boot
KERNEL_DIR = kernel
BUILD_DIR = build

# Output files
OS_IMAGE = myos.img

# Compiler flags
# Added -fno-pie and -fno-pic to prevent relocation errors
# Added -m32 here to ensure all C files compile for x86
CFLAGS = -m32 -ffreestanding -fno-stack-protector -fno-pie -fno-pic \
         -nostdlib -nodefaultlibs -O2 -Wall -Wextra -I$(KERNEL_DIR)

# Linker flags
# Added -no-pie to ensure the final binary is static
LDFLAGS = -m elf_i386 -T linker.ld -nostdlib -no-pie

# NASM flags
NASM_FLAGS = -f bin

# Source files
STAGE1_SRC = $(BOOT_DIR)/stage1.asm
STAGE2_ENTRY_SRC = $(BOOT_DIR)/stage2_entry.asm
STAGE2_SRC = $(BOOT_DIR)/stage2.c

KERNEL_SRCS = $(wildcard $(KERNEL_DIR)/*.c)
KERNEL_ASM_SRCS = $(wildcard $(KERNEL_DIR)/*.asm)

# Object files
STAGE2_ENTRY_OBJ = $(BUILD_DIR)/stage2_entry.o
STAGE2_OBJ = $(BUILD_DIR)/stage2.o
KERNEL_OBJS = $(patsubst $(KERNEL_DIR)/%.c,$(BUILD_DIR)/%.o,$(KERNEL_SRCS))
KERNEL_ASM_OBJS = $(patsubst $(KERNEL_DIR)/%.asm,$(BUILD_DIR)/%.o,$(KERNEL_ASM_SRCS))

# All object files for kernel
ALL_KERNEL_OBJS = $(KERNEL_OBJS) $(KERNEL_ASM_OBJS)

.PHONY: all clean run debug

all: $(BUILD_DIR) $(OS_IMAGE)

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

# =============================================================================
# Stage 1 Bootloader (MBR)
# =============================================================================
$(BUILD_DIR)/stage1.bin: $(STAGE1_SRC)
	$(NASM) -f bin $< -o $@

# =============================================================================
# Stage 2 Bootloader
# =============================================================================
$(BUILD_DIR)/stage2_entry.bin: $(STAGE2_ENTRY_SRC)
	$(NASM) -f bin $< -o $@

$(BUILD_DIR)/stage2.o: $(STAGE2_SRC)
	$(CC) $(CFLAGS) -c $< -o $@

STAGE2_LD = stage2.ld

$(BUILD_DIR)/stage2.elf: $(BUILD_DIR)/stage2.o $(STAGE2_LD)
	$(LD) -m elf_i386 -T $(STAGE2_LD) -o $@ $<

$(BUILD_DIR)/stage2_c.bin: $(BUILD_DIR)/stage2.elf
	$(OBJCOPY) -O binary $< $@

$(BUILD_DIR)/stage2.bin: $(BUILD_DIR)/stage2_entry.bin $(BUILD_DIR)/stage2_c.bin
	cat $^ > $@

# =============================================================================
# Kernel
# =============================================================================

# Compile C files
$(BUILD_DIR)/%.o: $(KERNEL_DIR)/%.c
	$(CC) $(CFLAGS) -c $< -o $@

# Compile ASM files (ISR/Switch)
$(BUILD_DIR)/%.o: $(KERNEL_DIR)/%.asm
	$(NASM) -f elf32 $< -o $@

# Link Kernel
# Changed _kernel_main to kernel_main to match standard ELF symbols
$(BUILD_DIR)/kernel.bin: $(ALL_KERNEL_OBJS)
	$(LD) $(LDFLAGS) $^ -o $(BUILD_DIR)/kernel.exe -e kernel_main
	$(OBJCOPY) -O binary $(BUILD_DIR)/kernel.exe $@

# =============================================================================
# Create disk image
# =============================================================================
$(OS_IMAGE): $(BUILD_DIR)/stage1.bin $(BUILD_DIR)/stage2.bin $(BUILD_DIR)/kernel.bin
	dd if=/dev/zero of=$(OS_IMAGE) bs=1M count=10 2>/dev/null
	dd if=$(BUILD_DIR)/stage1.bin of=$(OS_IMAGE) conv=notrunc bs=512 seek=0 2>/dev/null
	dd if=$(BUILD_DIR)/stage2.bin of=$(OS_IMAGE) conv=notrunc bs=512 seek=1 2>/dev/null
	dd if=$(BUILD_DIR)/kernel.bin of=$(OS_IMAGE) conv=notrunc bs=512 seek=5 2>/dev/null
	@echo "OS image created: $(OS_IMAGE)"

# =============================================================================
# Emulation
# =============================================================================
run: $(OS_IMAGE)
	qemu-system-i386 -drive format=raw,file=$(OS_IMAGE) -m 32M -vga std

debug: $(OS_IMAGE)
	qemu-system-i386 -drive format=raw,file=$(OS_IMAGE) -m 32M -vga std \
		-d int,cpu_reset -no-reboot -no-shutdown

clean:
	rm -rf $(BUILD_DIR) $(OS_IMAGE)

