// Start of the hostile program in attack.c, and the parts of it that C cannot say.

	.arch_extension fp
	.arch_extension simd

	// Saves every register at sp, as struct saved in attack.c.
	.macro	save
	.irp	n, 0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30
	str	x\n, [sp, #(8 * \n)]
	.endr
	mrs	x0, nzcv
	mrs	x1, tpidr_el0
	mrs	x2, fpcr
	mrs	x3, fpsr
	str	x0, [sp, #248]
	stp	x1, x2, [sp, #256]
	str	x3, [sp, #272]
	.irp	n, 0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31
	str	q\n, [sp, #(288 + 16 * \n)]
	.endr
	.endm

	.macro	value reg, n		// PATTERN in attack.c
	mov	\reg, #(0xa500 + \n)
	movk	\reg, #(0x5a00 + \n), lsl #48
	.endm

	.text
	.global	_start
_start:
	sub	sp, sp, #800
	save
	mov	x0, sp
	add	x1, sp, #800
	bl	start

// int keeps(void): gives every register a value, works for several ticks of the
// kernel's timer, makes a system call and returns what kept() says about them.
	.global	keeps
keeps:
	stp	x29, x30, [sp, #-96]!
	stp	x19, x20, [sp, #16]
	stp	x21, x22, [sp, #32]
	stp	x23, x24, [sp, #48]
	stp	x25, x26, [sp, #64]
	stp	x27, x28, [sp, #80]
	sub	sp, sp, #800
	.irp	n, 0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31
	value	x0, \n
	fmov	d\n, x0
	ins	v\n\().d[1], x0
	.endr
	value	x0, 32
	msr	tpidr_el0, x0
	mov	x0, #(1 << 24)		// FPCR: flush to zero
	msr	fpcr, x0
	mov	x0, #0x1f		// FPSR: every kind of error seen
	msr	fpsr, x0
	.irp	n, 0,1,2,3,4,5,6,7,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30
	value	x\n, \n
	.endr
	mov	x8, #0x8000000		// 100 ms or more in QEMU
1:	subs	x8, x8, #1		// leaves Z and C set
	b.ne	1b
	str	x0, [sp, #280]		// x0_before: the call replaces it
	mov	x8, #215		// munmap, which refuses the address in x0
	svc	#0
	save
	mov	x0, sp
	bl	kept
	add	sp, sp, #800
	ldp	x19, x20, [sp, #16]
	ldp	x21, x22, [sp, #32]
	ldp	x23, x24, [sp, #48]
	ldp	x25, x26, [sp, #64]
	ldp	x27, x28, [sp, #80]
	ldp	x29, x30, [sp], #96
	ret
