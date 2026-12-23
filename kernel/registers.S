// uint64_t keeps_registers(void), for the test keep_registers. Gives x0 to x30
// a value each, waits for an interrupt and returns 1 if all of them, sp and the
// flags came back. Assembly, because C cannot say what each register holds.

	.macro	value reg, n
	mov	\reg, #(0xa500 + \n)	// both ends of the register, so a 32-bit
	movk	\reg, #(0x5a00 + \n), lsl #48 // save is caught as well
	.endm

	.text
	.global	keeps_registers
keeps_registers:
	stp	x29, x30, [sp, #-96]!
	stp	x19, x20, [sp, #16]
	stp	x21, x22, [sp, #32]
	stp	x23, x24, [sp, #48]
	stp	x25, x26, [sp, #64]
	stp	x27, x28, [sp, #80]
	sub	sp, sp, #256
	mov	x0, sp
	str	x0, [sp, #248]
	cmp	xzr, xzr		// sets Z and C, clears N and V
	.irp	n, 0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30
	value	x\n, \n
	.endr
	wfi				// the interrupt is taken here, or just before
	.irp	n, 0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30
	str	x\n, [sp, #(8 * \n)]
	.endr
	mrs	x3, nzcv
	mov	x0, #0
	mov	x1, #0x60000000
	cmp	x3, x1
	b.ne	1f
	ldr	x1, [sp, #248]
	mov	x2, sp
	cmp	x1, x2
	b.ne	1f
	.irp	n, 0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30
	ldr	x1, [sp, #(8 * \n)]
	value	x2, \n
	cmp	x1, x2
	b.ne	1f
	.endr
	mov	x0, #1
1:	add	sp, sp, #256
	ldp	x19, x20, [sp, #16]
	ldp	x21, x22, [sp, #32]
	ldp	x23, x24, [sp, #48]
	ldp	x25, x26, [sp, #64]
	ldp	x27, x28, [sp, #80]
	ldp	x29, x30, [sp], #96
	ret
