// The regular timer interrupt: the CPU's virtual timer, through the GICv2 of
// QEMU's virt machine. C, because Blood has no volatile memory access and cannot
// reach system registers.
//
// timer_interrupt may arrive in the middle of any Blood code, when the
// thread-local state of Blood's runtime can be half changed. So nothing in this
// file calls Blood, the C library in libc.c or anything else that keeps state,
// apart from unexpected_interrupt, which never returns. test.sh checks that.

#include <stdint.h>

#define GICD ((volatile uint32_t *)(KERNEL_BASE + 0x08000000)) // distributor
#define GICC ((volatile uint32_t *)(KERNEL_BASE + 0x08010000)) // CPU interface
#define GICD_CTLR GICD[0x000 / 4]
#define GICD_ISENABLER0 GICD[0x100 / 4]
#define GICC_CTLR GICC[0x00 / 4]
#define GICC_PMR GICC[0x04 / 4]
#define GICC_IAR GICC[0x0c / 4]
#define GICC_EOIR GICC[0x10 / 4]
#define TIMER_ID 27    // the virtual timer: private interrupt 11, after 16 software ones
#define SPURIOUS 1023  // the GIC has nothing to hand over after all

_Noreturn void unexpected_interrupt(void); // start.S

static volatile uint64_t ticks;

// Blood's Timer service.
uint64_t timer_ticks(void)
{
	return ticks;
}

// Milliseconds on the CPU's counter, which runs without interrupts. The isb keeps
// the CPU from reading it early.
uint64_t milliseconds(void)
{
	uint64_t count, frequency;
	__asm__ volatile("isb\n\tmrs %0, cntvct_el0" : "=r"(count));
	__asm__ volatile("mrs %0, cntfrq_el0" : "=r"(frequency));
	return count / (frequency / 1000);
}

// Sets the next interrupt 10 ms from now, which also ends the current one. The
// isb makes that take effect before the GIC hears that we are done.
static void set_next_tick(void)
{
	uint64_t frequency;
	__asm__ volatile("mrs %0, cntfrq_el0" : "=r"(frequency));
	__asm__ volatile("msr cntv_tval_el0, %0\n\tisb" : : "r"(frequency / 100));
}

void timer_start(void)
{
	GICD_ISENABLER0 = 1u << TIMER_ID;
	GICD_CTLR = 1;
	GICC_PMR = 0xff; // let every priority through
	GICC_CTLR = 1;
	set_next_tick();
	// Turn the timer on, then unmask interrupts, and SErrors with them so
	// that a late bus error is reported.
	__asm__ volatile("msr cntv_ctl_el0, %0\n\tisb\n\tmsr daifclr, #6" : : "r"(1ul));
}

// Called by the interrupt entry in start.S, with interrupts masked.
void timer_interrupt(void)
{
	uint32_t id = GICC_IAR;
	if ((id & 0x3ff) == SPURIOUS)
		return;
	if ((id & 0x3ff) != TIMER_ID)
		unexpected_interrupt(); // nothing else was turned on
	// The GIC can hand over one tick twice: it may hear that we are done before it
	// hears that the timer has stopped asking. So ask the timer (ISTATUS).
	uint64_t control;
	__asm__ volatile("mrs %0, cntv_ctl_el0" : "=r"(control));
	if (control & 1 << 2) {
		ticks++;
		set_next_tick();
	}
	GICC_EOIR = id;
}
