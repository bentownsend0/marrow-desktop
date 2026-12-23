/* Memory layout for QEMU's virt machine, where RAM starts at 0x40000000.
   The Makefile links with --orphan-handling=error, so every input section
   must be named here. */

ENTRY(_start)

SECTIONS
{
	/* QEMU puts the device tree at the start of RAM, so start above it. */
	. = 0x40080000;
	.text : { *(.text .text.*) }
	/* .blood_blame holds the names Blood's runtime prints in a trap report. */
	.rodata : { *(.rodata .rodata.*) *(.blood_blame) }
	/* Memory that can be written to starts a page of its own. */
	. = ALIGN(4096);
	/* Addresses the Blood library loads from; the linker fills them in. */
	.got : { *(.got) }
	/* The first copy of Blood's thread-local data. start.S copies .tdata
	   to tls_data in .bss, where .tbss follows it already cleared. */
	.tdata : { tdata_start = .; *(.tdata .tdata.*) tdata_end = .; }
	.tbss : { *(.tbss .tbss.*) }
	.data : { *(.data .data.*) }
	/* start.S clears .bss 16 bytes at a time. */
	.bss : ALIGN(16) {
		bss_start = .;
		*(.bss .bss.*) *(COMMON)
		/* TPIDR_EL0 points at tls_block. On arm64 a thread's variables
		   start 16 bytes after it, rounded up to their alignment. */
		. = ALIGN(MAX(ALIGNOF(.tdata), ALIGNOF(.tbss)));
		tls_block = .;
		. += ALIGN(16, MAX(ALIGNOF(.tdata), ALIGNOF(.tbss)));
		tls_data = .;
		. += ADDR(.tbss) + SIZEOF(.tbss) - ADDR(.tdata);
		. = ALIGN(16);
		bss_end = .;
	}
	/* The linker computes each variable's offset from the first copy, so the
	   copy in .bss only matches if .tdata has the alignment of both. */
	ASSERT(ADDR(.tdata) % MAX(ALIGNOF(.tdata), ALIGNOF(.tbss)) == 0, "thread-local data is not aligned")
	/* Not loaded: compiler notes and the symbol table. */
	.comment 0 : { *(.comment) }
	.symtab 0 : { *(.symtab) }
	.strtab 0 : { *(.strtab) }
	.shstrtab 0 : { *(.shstrtab) }
}
