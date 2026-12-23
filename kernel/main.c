// The kernel's C code. start.S calls kernel_main at EL1 with the MMU off.

#include <stdint.h>

// PL011 serial port of QEMU's virt machine.
#define UART_BASE 0x09000000UL
#define UART_DR (*(volatile uint32_t *)(UART_BASE + 0x00))
#define UART_FR (*(volatile uint32_t *)(UART_BASE + 0x18))
#define UART_CR (*(volatile uint32_t *)(UART_BASE + 0x30))
#define FR_TXFF (1u << 5) // transmit queue full
#define CR_UARTEN (1u << 0)
#define CR_TXE (1u << 8)

_Noreturn void power_off(void); // start.S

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

static void put_hex(uint64_t v)
{
	put_str("0x");
	for (int shift = 60; shift >= 0; shift -= 4)
		put_char("0123456789abcdef"[(v >> shift) & 0xf]);
}

// Called by every entry of the exception table in start.S.
_Noreturn void exception(uint64_t vector, uint64_t esr, uint64_t elr, uint64_t far)
{
	uart_enable(); // the fault may have come before kernel_main
	put_str("Exception at vector ");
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

void kernel_main(void)
{
#ifdef TEST_HANG
	for (;;) // test.sh checks that a kernel that prints nothing fails
		__asm__ volatile("wfe");
#endif
#ifdef TEST_FAULT
	// test.sh checks each number this prints. Nothing is at this address.
	__asm__ volatile(".globl test_fault\ntest_fault: ldr xzr, [%0]" : : "r"(0x300000000));
#endif
	uart_enable();
	put_str("Marrow kernel started\n");
}
