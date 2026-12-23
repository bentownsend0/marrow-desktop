// Start-up code for QEMU's virt machine. QEMU jumps to _start with the MMU off.
// This gets one CPU to EL1 with an exception table, a stack and a cleared .bss,
// then calls kernel_main and powers the machine off when it returns.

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
	mov	x0, #0x0800		// SCTLR_EL1 is unknown after reset into EL2: set
	movk	x0, #0x30d0, lsl #16	// only its RES1 bits, so MMU, caches off, little-endian
	msr	sctlr_el1, x0
	mov	x0, #0x3c5		// SPSR_EL2: return to EL1h with D, A, I and F masked
	msr	spsr_el2, x0
	adr	x0, 1f
	msr	elr_el2, x0
	eret
1:
	adr	x0, vectors
	msr	vbar_el1, x0
	isb				// use the new table from the next instruction

	adrp	x0, stack_top
	add	x0, x0, :lo12:stack_top
	mov	sp, x0

	// The linker script aligns both ends to 16 bytes.
	adrp	x0, bss_start
	add	x0, x0, :lo12:bss_start
	adrp	x1, bss_end
	add	x1, x1, :lo12:bss_end
2:	cmp	x0, x1
	b.hs	3f
	stp	xzr, xzr, [x0], #16
	b	2b
3:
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

// EL1 exception table: 16 entries of 0x80 bytes, 2 KiB aligned. Every entry
// passes its number to fault, which reports the exception and stops.
	.balign	0x800
vectors:
	.irp	n, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15
	.balign	0x80
	mov	x0, #\n
	b	fault
	.endr

fault:
	mrs	x1, esr_el1
	mrs	x2, elr_el1
	mrs	x3, far_el1
	adrp	x4, stack_top		// reset the stack: a bad stack may be the fault
	add	x4, x4, :lo12:stack_top
	mov	sp, x4
	b	exception		// never returns

	.section .bss.stack, "aw", %nobits
	.balign	16
	.space	0x4000
stack_top:
