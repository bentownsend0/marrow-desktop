/* Memory layout for QEMU's virt machine, where RAM starts at 0x40000000.
   Code, constants and data each start a 2 MiB block, because the tables in
   start.S give each block its own permissions. The kernel runs at KERNEL_BASE,
   set in the Makefile, above the physical addresses it is loaded at.
   The Makefile links with --orphan-handling=error, so every input section
   must be named here. */

ENTRY(_start)

SECTIONS
{
	/* QEMU puts the device tree at the start of RAM, so start above it. */
	. = KERNEL_BASE + 0x40200000;
	.text : AT(ADDR(.text) - KERNEL_BASE) { *(.text .text.*) }
	ASSERT(. <= KERNEL_BASE + 0x40400000, "the code does not fit its block")

	. = KERNEL_BASE + 0x40400000;
	/* .blood_blame holds the names Blood's runtime prints in a trap report. */
	.rodata : { *(.rodata .rodata.*) *(.blood_blame) }
	/* Constants that hold addresses, then addresses the Blood library loads
	   from. The linker fills both in, so nothing writes to them later. */
	.data.rel.ro : { *(.data.rel.ro .data.rel.ro.*) }
	.got : { *(.got) }
	/* The first copy of Blood's thread-local data. start.S copies .tdata
	   to tls_data in .bss, where .tbss follows it already cleared. */
	.tdata : { tdata_start = .; *(.tdata .tdata.*) tdata_end = .; }
	.tbss : { *(.tbss .tbss.*) }
	ASSERT(. <= KERNEL_BASE + 0x40600000, "the constants do not fit their block")

	/* The block at 0x40600000 stays unmapped, so a stack that grows too far
	   faults. The stack must come first here. */
	. = KERNEL_BASE + 0x40800000;
	.stack : { *(.stack) }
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
	ASSERT(. <= KERNEL_BASE + 0x40a00000, "the data does not fit its block")
	/* A program's 16 MiB, 8 blocks of plain RAM. Nothing is loaded there. */
	user_memory = KERNEL_BASE + 0x41000000;
	/* The linker computes each variable's offset from the first copy, so the
	   copy in .bss only matches if .tdata has the alignment of both. */
	ASSERT(ADDR(.tdata) % MAX(ALIGNOF(.tdata), ALIGNOF(.tbss)) == 0, "thread-local data is not aligned")
	/* Not loaded: compiler notes and the symbol table. */
	.comment 0 : { *(.comment) }
	.symtab 0 : { *(.symtab) }
	.strtab 0 : { *(.strtab) }
	.shstrtab 0 : { *(.shstrtab) }
}
