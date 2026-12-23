// The kernel's C code. start.S calls kernel_main at EL1 with the MMU on.

#include <stddef.h>
#include <stdint.h>

// PL011 serial port of QEMU's virt machine.
#define UART_BASE (KERNEL_BASE + 0x09000000)
#define UART_DR (*(volatile uint32_t *)(UART_BASE + 0x00))
#define UART_FR (*(volatile uint32_t *)(UART_BASE + 0x18))
#define UART_CR (*(volatile uint32_t *)(UART_BASE + 0x30))
#define FR_TXFF (1u << 5) // transmit queue full
#define CR_UARTEN (1u << 0)
#define CR_TXE (1u << 8)

#define GUARD_SIZE 0x200000 // the unmapped block under the stack, see kernel.ld

_Noreturn void power_off(void); // start.S
extern char stack_bottom[];      // start.S
void timer_start(void);          // timer.c
uint64_t timer_ticks(void);      // timer.c

// Blood code in blood/kernel.blood, and the trap record of Blood's runtime.
// A trap inside blood_main makes it return 0 and leaves a code other than 0.
uint64_t blood_main(uint64_t index);
int32_t blood_last_trap_code(void);
const char *blood_last_trap_msg(void);

// QEMU sends without these bits, but the PL011 needs them to transmit.
static void uart_enable(void)
{
	UART_CR = CR_UARTEN | CR_TXE;
}

static void put_char(char c)
{
	while (UART_FR & FR_TXFF) {
	}
	UART_DR = (unsigned char)c;
}

static void put_str(const char *s)
{
	while (*s)
		put_char(*s++);
}

// Blood's Serial service: Blood cannot touch device registers itself.
void serial_write(const unsigned char *s, size_t n)
{
	while (n--)
		put_char((char)*s++);
}

static void put_hex(uint64_t v)
{
	put_str("0x");
	for (int shift = 60; shift >= 0; shift -= 4)
		put_char("0123456789abcdef"[(v >> shift) & 0xf]);
}

// Says what an exception was, from the Arm manual's exception classes (bits
// 26-31 of ESR) and fault status codes (bits 0-5). Adds the address when FAR
// holds it: a bus error (code 0x10) can leave FAR unknown, and bit 10 of ESR says
// so. Anything not named here still has its raw registers printed.
static void put_cause(uint64_t vector, uint64_t esr, uint64_t far)
{
	unsigned class = esr >> 26 & 0x3f;
	unsigned status = esr >> 2 & 0xf; // without the table level
	int run = class == 0x21;
	int write = class == 0x25 && (esr & 1 << 6);
	const char *cause = 0;

	if (vector % 4 != 0) { // ESR and FAR describe something else, or nothing
		put_str(vector % 4 == 3 ? "system error" : "unexpected interrupt");
		return;
	}
	if ((run || class == 0x25) && !(esr & 1 << 5)) {
		if (status == 1 && !run && far < (uintptr_t)stack_bottom &&
		    far >= (uintptr_t)stack_bottom - GUARD_SIZE)
			cause = "stack overflow";
		else if (status == 1)
			cause = run ? "running unmapped memory" :
				write ? "write to unmapped memory" : "read from unmapped memory";
		else if (status == 3)
			cause = run ? "running memory that is not code" :
				write ? "write to read-only memory" : "read refused";
		else if ((esr & 0x3f) == 0x10)
			cause = "bus error";
		else if (status == 5)
			cause = "bus error in the page tables";
	} else if (class == 0x25 && (esr & 0x3f) == 0x21) {
		cause = "unaligned access";
	}
	if (cause) {
		put_str(cause);
		put_str(" at ");
		if ((esr & 0x3f) == 0x10 && (esr & 1 << 10))
			put_str("an unknown address");
		else
			put_hex(far);
	} else {
		put_str(class == 0x3c ? "breakpoint instruction" :
			class == 0x00 ? "unknown instruction" : "not named here");
	}
}

// Called by every entry of the exception table in start.S that does not return.
// C, because the exception may have stopped Blood code half way, so Blood cannot
// run again.
_Noreturn void exception(uint64_t vector, uint64_t esr, uint64_t elr, uint64_t far)
{
	uart_enable(); // the fault may have come before kernel_main
	put_str("Exception: ");
	put_cause(vector, esr, far);
	put_str(", by the instruction at ");
	put_hex(elr);
	put_str("\nException at vector ");
	put_hex(vector);
	put_str(", ESR ");
	put_hex(esr);
	put_str(", ELR ");
	put_hex(elr);
	put_str(", FAR ");
	put_hex(far);
	put_str("\n");
	power_off();
}

// The memory type that the page table gives an address, as MAIR_EL1 holds it, or
// -1 if the kernel cannot read there.
static int memory_type(uintptr_t address)
{
	uint64_t par;
	__asm__ volatile("at s1e1r, %1\n\tisb\n\tmrs %0, par_el1" : "=r"(par) : "r"(address));
	return par & 1 ? -1 : (int)(par >> 56);
}

#ifdef TEST
#include "tests.c"
#endif

void kernel_main(void)
{
#ifdef TEST_HANG
	for (;;) // test.sh checks that a kernel that prints nothing fails
		__asm__ volatile("wfe");
#endif
#ifdef TEST_FAULT
	// test.sh checks each number this prints.
	__asm__ volatile(".globl test_fault\ntest_fault: brk #1");
#endif
	uart_enable();
	put_str("Marrow kernel started\n");
	// QEMU works with any memory type, but hardware does not: Device memory
	// for the serial port, cacheable Normal memory for the kernel.
	if (memory_type(UART_BASE) != 0x00 || memory_type((uintptr_t)kernel_main) != 0xff) {
		put_str("The page table gives the wrong memory types\n");
		power_off();
	}
	timer_start();
#ifdef TEST
	TEST(); // tests.c
	power_off();
#endif
#ifdef TEST_BLOOD_PANIC
	uint64_t item = blood_main(3); // test.sh checks that a Blood trap is reported
#else
	uint64_t item = blood_main(0);
#endif
	if (blood_last_trap_code() != 0) {
		put_str("Blood failed: ");
		put_str(blood_last_trap_msg());
		put_str("\n");
		power_off();
	}
	if (item != 1)
		put_str("Blood returned the wrong item\n");
}
