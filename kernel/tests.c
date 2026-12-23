// Tests that need a kernel of their own, because most of them stop the machine.
// main.c includes this file when TEST names a function here, which then runs
// instead of Blood. test.sh checks what it prints.
//
// Each refused access comes after an access of the same kind that must work, so
// a broken kernel cannot pass. The line in between names the address, and test.sh
// compares it with the one in the report.

// Hides where a pointer came from, so the compiler cannot reject the access.
static uintptr_t hidden(const volatile void *p)
{
	__asm__("" : "+r"(p));
	return (uintptr_t)p;
}

static void now(const char *what, uintptr_t address)
{
	put_str(what);
	put_str(" next at ");
	put_hex(address);
	put_str("\n");
}

#define WORD(address) (*(volatile uint32_t *)(address))
#define RET 0xd65f03c0 // the instruction `ret`

__asm__(".text\nreturns: ret\n"); // only a `ret`, in code
void returns(void);
static uint32_t returns_data = RET;
static const uint32_t returns_constant = RET;

static void run(uintptr_t address)
{
	((void (*)(void))address)();
}

void write_code(void)
{
	WORD(hidden(&returns_data)) = RET;
	uintptr_t code = hidden((void *)returns);
	uint32_t word = WORD(code);
	now("write", code);
	WORD(code) = word;
}

void write_constants(void)
{
	WORD(hidden(&returns_data)) = RET;
	uintptr_t constant = hidden(&returns_constant);
	uint32_t word = WORD(constant);
	now("write", constant);
	WORD(constant) = word;
}

// Runs a `ret` in code, then the same instruction or a readable address elsewhere.
static void run_elsewhere(uintptr_t address)
{
	run(hidden((void *)returns));
	(void)WORD(address);
	now("run", address);
	run(address);
}

void run_data(void)
{
	run_elsewhere(hidden(&returns_data));
}

void run_constants(void)
{
	run_elsewhere(hidden(&returns_constant));
}

void run_devices(void)
{
	run_elsewhere(UART_BASE);
}

static __attribute__((noinline)) uint32_t dive(uint32_t depth)
{
	volatile uint32_t frame[64];
	frame[0] = depth;
	if (WORD(hidden(&returns_data)) == RET) // always, but the compiler cannot know
		dive(depth + 1);
	return frame[0];
}

void overflow_stack(void)
{
	WORD(stack_bottom) = 0; // the last word of the stack is usable
	now("overflow", (uintptr_t)stack_bottom);
	dive(0);
}

void read_unmapped(void)
{
	(void)WORD(hidden(&returns_data));
	uintptr_t unused_ram = KERNEL_BASE + 0x40000000;
	now("read", unused_ram);
	(void)WORD(unused_ram);
}

// The user half mapped the kernel for a moment during start-up.
void read_user_half(void)
{
	uintptr_t data = hidden(&returns_data);
	(void)WORD(data);
	now("read", data - KERNEL_BASE);
	(void)WORD(data - KERNEL_BASE);
}

// QEMU always knows the address, so this makes up the kinds of bus error: with an
// address, without one, and in the page tables, where bit 10 says nothing.
void name_bus_errors(void)
{
	put_cause(4, 0x96000010, 0x1234);
	put_str("\n");
	put_cause(4, 0x96000410, 0x1234);
	put_str("\n");
	put_cause(4, 0x96000416, 0x1234);
	put_str("\n");
}

// The GIC can hand over a tick that was already dealt with. This asks it to, with
// the next real one a second away. The kernel must not count it, but must end it.
static int mishandles_stale_interrupt(uint64_t frequency)
{
	uint64_t due, after, first;
	__asm__ volatile("msr cntv_tval_el0, %0\n\tisb" : : "r"(frequency));
	__asm__ volatile("mrs %0, cntv_cval_el0" : "=r"(due));
	first = timer_ticks();
	uintptr_t pending = KERNEL_BASE + 0x08000200; // GICD_ISPENDR0
	WORD(pending) = 1u << 27;
	while (WORD(pending) & 1u << 27) {
	}
	__asm__ volatile("mrs %0, cntv_cval_el0" : "=r"(after));
	uint32_t active = WORD(KERNEL_BASE + 0x08000300); // GICD_ISACTIVER0
	return timer_ticks() != first || after != due || active & 1u << 27;
}

uint64_t keeps_registers(void); // registers.S

void keep_registers(void)
{
	uint64_t frequency, start, end;
	__asm__ volatile("mrs %0, cntfrq_el0" : "=r"(frequency));
	uint64_t first = timer_ticks();
	while (timer_ticks() == first) {
	}
	__asm__ volatile("isb\n\tmrs %0, cntvct_el0" : "=r"(start));
	first = timer_ticks();
	while (timer_ticks() < first + 5) {
		if (!keeps_registers()) {
			put_str("An interrupt changed a register\n");
			return;
		}
	}
	__asm__ volatile("isb\n\tmrs %0, cntvct_el0" : "=r"(end));
	// Five gaps of 10 ms, but a slow host may cut the first short or add delays.
	uint64_t time = end - start;
	put_str(time < frequency / 25 ? "The timer ran too fast\n" :
		time > frequency / 4 ? "The timer ran too slowly\n" :
		mishandles_stale_interrupt(frequency) ? "An old interrupt was counted or not ended\n" :
			"Registers kept through 5 ticks\n");
}

// From libc.c.
int snprintf(char *buffer, size_t size, const char *format, ...);
void *memmove(void *d, const void *s, size_t n);
void *malloc(size_t n);
unsigned long getauxval(unsigned long type);
long syscall(long number, ...);
int *__errno_location(void);

static int same(const char *a, const char *b)
{
	while (*a && *a == *b)
		a++, b++;
	return *a == *b;
}

// The compiler would otherwise work out some of these from what C promises.
#define CHECK(what)                                      \
	do {                                             \
		if (!(what)) {                           \
			put_str("wrong: " #what "\n");   \
			return;                          \
		}                                        \
	} while (0)

// The parts of libc.c where a mistake would not show in a boot.
void c_library(void)
{
	char out[8];
	CHECK(snprintf(out, sizeof out, "%.*s", 5, "ab\0cd") == 2 && same(out, "ab"));
	CHECK(snprintf(out, sizeof out, "%.*s", 1, "ab") == 1 && same(out, "a"));
	CHECK(snprintf(out, sizeof out, "%.*s", -1, "ab") == 2 && same(out, "ab"));
	CHECK(snprintf(out, sizeof out, "%d %s", -12, "abcdef") == 10 && same(out, "-12 abc"));

	char up[] = "abcde", down[] = "abcde";
	memmove(up + 1, up, 4);
	memmove(down, down + 1, 4);
	CHECK(same(up, "aabcd") && same(down, "bcdee"));

	char *first = malloc(0), *second = malloc(0);
	CHECK(first && second && first != second);

	*__errno_location() = 0;
	CHECK(getauxval(23) == 0 && *__errno_location() == 0); // AT_SECURE
	CHECK(getauxval(16) == 0 && *__errno_location() == 2); // AT_HWCAP, ENOENT

	unsigned word = 1;
	CHECK(syscall(98, &word, 1 | 128, 1) == 0); // FUTEX_WAKE
	CHECK(syscall(98, &word, 0, 2) == -1 && *__errno_location() == 11); // FUTEX_WAIT, EAGAIN
	put_str("C library works\n");
}
