/* Memory layout for QEMU's virt machine, where RAM starts at 0x40000000. */

ENTRY(_start)

SECTIONS
{
	/* QEMU puts the device tree at the start of RAM, so start above it. */
	. = 0x40080000;
	.text : { *(.text .text.*) }
	.rodata : { *(.rodata .rodata.*) }
	/* Memory that can be written to starts a page of its own. */
	. = ALIGN(4096);
	.data : { *(.data .data.*) }
	/* start.S clears .bss 16 bytes at a time. */
	.bss : ALIGN(16) {
		bss_start = .;
		*(.bss .bss.*) *(COMMON)
		. = ALIGN(16);
		bss_end = .;
	}
}
