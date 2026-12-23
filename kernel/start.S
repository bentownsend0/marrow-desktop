// Start-up and exception entry code for QEMU's virt machine. QEMU jumps to
// _start with the MMU off, at the kernel's physical address. This gets one CPU
// to EL1 with an exception table, the MMU on, the kernel at its own addresses, a
// stack, a cleared .bss and thread-local storage for Blood, then calls
// kernel_main and powers the machine off when it returns.

// The kernel's half of the address space holds physical address p at
// KERNEL_BASE + p. The Makefile sets that number for the code and the linker.
// Addresses made with adr and adrp follow the program counter, so they are
// physical until the jump to the kernel's own addresses.

	.text
	.global	_start
_start:
	msr	daifset, #0xf		// mask interrupts: nothing can handle them yet

	// Only the CPU with affinity 0.0.0.0 boots. QEMU holds the others off,
	// but a loader that starts every CPU here must not run them over us.
	mrs	x0, mpidr_el1
	and	x1, x0, #0xffffff	// Aff2, Aff1, Aff0
	lsr	x0, x0, #32
	and	x0, x0, #0xff		// Aff3
	orr	x0, x0, x1
	cbnz	x0, park

	// Drop from EL2 to EL1 if started there. The kernel runs at EL1.
	mrs	x0, CurrentEL
	cmp	x0, #(2 << 2)		// CurrentEL keeps the level in bits 3:2
	b.ne	1f
	mov	x0, #(1 << 31)		// HCR_EL2: RW, EL1 is AArch64; nothing trapped
	msr	hcr_el2, x0
	msr	cntvoff_el2, xzr	// unknown after reset; the timer needs one value
	mov	x0, #0x0800		// SCTLR_EL1 is unknown after reset into EL2: set
	movk	x0, #0x30d0, lsl #16	// only its RES1 bits, so MMU, caches off, little-endian
	msr	sctlr_el1, x0
	mov	x0, #0x3c5		// SPSR_EL2: return to EL1h with D, A, I and F masked
	msr	spsr_el2, x0
	adr	x0, 1f
	msr	elr_el2, x0
	eret
1:
	// Exceptions are taken at the kernel's own addresses, so one can be
	// reported from the moment the MMU is on, and none before.
	ldr	x0, =vectors
	msr	vbar_el1, x0

	// Blood's code makes unaligned accesses and uses exclusive loads and
	// stores. With the MMU off all memory is Device memory, which faults on
	// the first and does not promise the second.
	// Both halves use the same table for a moment: this code still runs at
	// physical addresses, and the user half then maps each to itself. The
	// tables are part of the loaded file and are never written, so they need
	// no cache maintenance beyond what a loader owes the whole file.
	adrp	x0, page_table
	msr	ttbr0_el1, x0
	msr	ttbr1_el1, x0
	mov	x0, #0xff00		// MAIR_EL1: attribute 0 Device-nGnRnE,
	msr	mair_el1, x0		// attribute 1 Normal write-back
	mov	x0, #0x3519		// TCR_EL1, the same for each half: 39-bit space from
	movk	x0, #0xb519, lsl #16	// level 1, 4 KiB granule, write-back shareable walks
	msr	tcr_el1, x0
	isb
	tlbi	vmalle1			// the TLB is unknown after reset
	dsb	nsh
	isb
	// SCTLR_EL1, every bit, because what is there now is not known: the RES1
	// bits, the MMU, data and instruction caches, stack pointer checks at EL1
	// and EL0, and WXN: nothing writable ever runs. Programs may use DC ZVA, WFI
	// and WFE, as on Linux, but not mask interrupts or manage caches.
	ldr	x0, =(0x30d00800 | 1 << 0 | 1 << 2 | 1 << 12 | 1 << 3 | 1 << 4 | 1 << 19 | 1 << 14 | 1 << 16 | 1 << 18)
	msr	sctlr_el1, x0
	isb
	ldr	x0, =2f
	br	x0			// from the physical address to the kernel's own
2:
	// Empty the user half: EPD0 makes every access there fault without
	// looking at a table. Then drop what the TLB kept from before.
	mrs	x0, tcr_el1
	orr	x0, x0, #(1 << 7)
	msr	tcr_el1, x0
	isb
	tlbi	vmalle1
	dsb	nsh
	isb

	adrp	x0, stack_top
	add	x0, x0, :lo12:stack_top
	mov	sp, x0

	// The linker script aligns both ends to 16 bytes.
	adrp	x0, bss_start
	add	x0, x0, :lo12:bss_start
	adrp	x1, bss_end
	add	x1, x1, :lo12:bss_end
3:	cmp	x0, x1
	b.hs	8f
	stp	xzr, xzr, [x0], #16
	b	3b
8:
	// Blood's runtime keeps per-thread state in thread-local storage, found
	// through TPIDR_EL0. Give the one thread a copy of .tdata; the rest of
	// its block, .tbss, lies in .bss and is already clear.
	adrp	x0, tdata_start
	add	x0, x0, :lo12:tdata_start
	adrp	x1, tdata_end
	add	x1, x1, :lo12:tdata_end
	adrp	x2, tls_data
	add	x2, x2, :lo12:tls_data
6:	cmp	x0, x1
	b.hs	7f
	ldrb	w3, [x0], #1
	strb	w3, [x2], #1
	b	6b
7:	adrp	x0, tls_block
	add	x0, x0, :lo12:tls_block
	msr	tpidr_el0, x0

	bl	kernel_main
	b	power_off

park:
	wfe
	b	park

// PSCI SYSTEM_OFF. QEMU takes PSCI calls on SMC when the CPU has EL2 and on
// HVC when it does not. With EL2, HVC would go to our own EL2, which has no
// exception table.
	.global	power_off
power_off:
	mov	w0, #0x0008		// function ID 0x84000008
	movk	w0, #0x8400, lsl #16
	mrs	x1, id_aa64pfr0_el1
	ubfx	x1, x1, #8, #4		// EL2 field: 0 if EL2 is not implemented
	cbz	x1, 4f
	smc	#0
	b	5f
4:	hvc	#0
5:	wfi				// only reached if the call fails
	b	5b

// EL1 exception table: 16 entries of 0x80 bytes, 2 KiB aligned. Entry 5, an
// interrupt while the kernel runs on its own stack, returns. Entries 8 and 9, a
// call or fault and an interrupt while a program runs, go back to user.c. Every
// other entry passes its number to fault, which reports the exception and stops.
	.balign	0x800
vectors:
	.irp	n, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15
	.balign	0x80
	.if	\n == 5
	b	interrupt
	.elseif	\n == 8 || \n == 9
	stp	x0, x1, [sp, #-16]!
	mov	x1, #\n
	b	user_stopped		// user_run.S
	.else
	mov	x0, #\n
	b	fault
	.endif
	.endr

// Called by timer_interrupt, which has no other way to report.
	.global	unexpected_interrupt
unexpected_interrupt:
	mov	x0, #5
fault:
	mrs	x1, esr_el1
	mrs	x2, elr_el1
	mrs	x3, far_el1
	adrp	x4, stack_top		// reset the stack: a bad stack may be the fault
	add	x4, x4, :lo12:stack_top
	mov	sp, x4
	b	exception		// never returns

// Saves the registers that C code may change; C code saves the others. The
// return address and flags stay in ELR_EL1 and SPSR_EL1: interrupts are masked
// until eret, and any other exception stops the machine. The interrupted code
// may be Blood in the middle of changing its thread-local data, so nothing
// called from here may be Blood or use thread-local storage.
interrupt:
	stp	x0, x1, [sp, #-160]!
	stp	x2, x3, [sp, #16]
	stp	x4, x5, [sp, #32]
	stp	x6, x7, [sp, #48]
	stp	x8, x9, [sp, #64]
	stp	x10, x11, [sp, #80]
	stp	x12, x13, [sp, #96]
	stp	x14, x15, [sp, #112]
	stp	x16, x17, [sp, #128]
	stp	x18, x30, [sp, #144]
	bl	timer_interrupt
	ldp	x2, x3, [sp, #16]
	ldp	x4, x5, [sp, #32]
	ldp	x6, x7, [sp, #48]
	ldp	x8, x9, [sp, #64]
	ldp	x10, x11, [sp, #80]
	ldp	x12, x13, [sp, #96]
	ldp	x14, x15, [sp, #112]
	ldp	x16, x17, [sp, #128]
	ldp	x18, x30, [sp, #144]
	ldp	x0, x1, [sp], #160
	eret

// The kernel's translation tables. Bits: 0 valid, 1 points to a table, 2-4 MAIR
// attribute, 7 read only, 8-9 inner shareable, 10 accessed, 53 never executed at
// EL1, 54 never executed at EL0. EL0 has no access. Whatever has no entry is
// unmapped, including the RAM outside the kernel and the program's memory.
	.section .rodata.page_table, "a"
	.balign	4096
page_table:				// level 1: 1 GiB each
	.quad	0x0060000000000401	// 0 to 1 GiB, devices: read, write
	.quad	ram_table - KERNEL_BASE + 3
	.fill	510, 8, 0
ram_table:				// level 2: 2 MiB each, from 0x40000000
	.quad	0			// QEMU's device tree
	.quad	0x0040000040200785	// code: read, run
	.quad	0x0060000040400785	// constants: read
	.quad	0			// the guard under the stack
	.quad	0x0060000040800705	// stack and data: read, write
	.fill	3, 8, 0
	.irp	n, 0, 1, 2, 3, 4, 5, 6, 7 // the program's memory, for the kernel: read, write
	.quad	user_memory - KERNEL_BASE + \n * 0x200000 + 0x0060000000000705
	.endr
	.fill	496, 8, 0

	.section .stack, "aw", %nobits
	.balign	16
	.global	stack_bottom
stack_bottom:
	.space	0x4000
stack_top:
