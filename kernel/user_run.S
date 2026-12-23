// Entering and leaving a program at EL0, and the program itself.

	.arch_extension fp
	.arch_extension simd

	// x2 to x29, at 8 bytes each from x0.
	.macro	pairs op
	\op	x2, x3, [x0, #16]
	\op	x4, x5, [x0, #32]
	\op	x6, x7, [x0, #48]
	\op	x8, x9, [x0, #64]
	\op	x10, x11, [x0, #80]
	\op	x12, x13, [x0, #96]
	\op	x14, x15, [x0, #112]
	\op	x16, x17, [x0, #128]
	\op	x18, x19, [x0, #144]
	\op	x20, x21, [x0, #160]
	\op	x22, x23, [x0, #176]
	\op	x24, x25, [x0, #192]
	\op	x26, x27, [x0, #208]
	\op	x28, x29, [x0, #224]
	.endm
	// x19 to x30, which C expects a function to keep.
	.macro	kept op
	\op	x19, x20, [sp]
	\op	x21, x22, [sp, #16]
	\op	x23, x24, [sp, #32]
	\op	x25, x26, [sp, #48]
	\op	x27, x28, [sp, #64]
	\op	x29, x30, [sp, #80]
	.endm

	.text
// uint64_t user_run(uint64_t *registers): runs the program with these registers
// until its next exception. Saves them again, with the cause, and returns the
// number of the exception table entry. Loads every register, so the program sees
// nothing of the kernel's. TPIDR_EL0 belongs to whichever of the two runs.
	.global	user_run
user_run:
	msr	daifset, #6		// an interrupt would overwrite ELR and SPSR
	sub	sp, sp, #112
	kept	stp
	mrs	x1, tpidr_el0
	stp	x0, x1, [sp, #96]
	ldp	x1, x2, [x0, #(8 * 31)]
	msr	sp_el0, x1
	msr	elr_el1, x2
	ldp	x1, x2, [x0, #(8 * 33)]
	msr	spsr_el1, x1
	msr	tpidr_el0, x2
	// shortcut: drops the whole TLB every time, in case Blood changed a page.
	// Drop single pages when the speed of system calls matters.
	dsb	ishst
	tlbi	vmalle1
	dsb	nsh
	isb
	pairs	ldp
	ldr	x30, [x0, #(8 * 30)]
	ldp	x0, x1, [x0]
	eret

// From the exception table, with x0 and x1 on the stack and the entry's number in
// x1. The floating point registers stay as they are: only programs use them.
	.global	user_stopped
user_stopped:
	ldr	x0, [sp, #(16 + 96)]
	pairs	stp
	str	x30, [x0, #(8 * 30)]
	ldp	x2, x3, [sp], #16
	stp	x2, x3, [x0]
	mrs	x2, sp_el0
	mrs	x3, elr_el1
	stp	x2, x3, [x0, #(8 * 31)]
	mrs	x2, spsr_el1
	mrs	x3, tpidr_el0
	stp	x2, x3, [x0, #(8 * 33)]
	mrs	x2, esr_el1
	mrs	x3, far_el1
	stp	x2, x3, [x0, #(8 * 35)]
	ldr	x2, [sp, #104]
	msr	tpidr_el0, x2
	mov	x0, x1
	kept	ldp
	add	sp, sp, #112
	msr	daifclr, #6
	isb				// a waiting interrupt is taken here
	ret

// Linux starts a program with these clear. The kernel's test for floating point
// instructions leaves this function out by its name.
	.global	user_clear_vectors
user_clear_vectors:
	.irp	n, 0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15,16,17,18,19,20,21,22,23,24,25,26,27,28,29,30,31
	movi	v\n\().2d, #0
	.endr
	msr	fpcr, xzr
	msr	fpsr, xzr
	ret

	.section .rodata.hello, "a"
	.global	hello, hello_end
	.balign	8
hello:	.incbin	"build/hello"
hello_end:
