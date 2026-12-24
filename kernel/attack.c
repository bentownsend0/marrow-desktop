// A hostile program for the tests. Its last argument, or its name if it has none,
// says what to do. The first cases need nothing but the calls in
// docs/research/user-mode.md, so test.sh runs them on Linux as well and compares.
// Each of the others makes an access that must work, prints the address of one that
// must not, then tries it.

#include <stddef.h>
#include <stdint.h>

#define PAGE 4096l
#define END 0x1000000l                      // of the addresses a program has
#define CANARY (KERNEL_BASE + 0x409ffff8)   // tests.c keeps a number there
#define KERNEL_CODE (KERNEL_BASE + 0x40200000)
#define UNMAPPED 0x10000l
#define PATTERN(n) ((0x5a00ul + (n)) << 48 | (0xa500ul + (n)))

enum { OPENAT = 56, WRITE = 64, EXIT_GROUP = 94, SET_TID_ADDRESS = 96, FUTEX = 98,
       SIGALTSTACK = 132, SIGACTION = 134, SIGPROCMASK = 135, BRK = 214, MUNMAP = 215,
       MMAP = 222, MADVISE = 233 };
enum { EPERM = 1, ENOENT = 2, EBADF = 9, ENOMEM = 12, EFAULT = 14, EINVAL = 22 };

struct saved { // attack_start.S has the same layout
	uint64_t x[31], nzcv, tpidr, fpcr, fpsr, x0_before, v[32][2]; // only keeps sets x0_before
};

int keeps(void); // attack_start.S

static long call(long number, long a, long b, long c, long d, long e, long f)
{
	register long x8 __asm__("x8") = number;
	register long x0 __asm__("x0") = a;
	register long x1 __asm__("x1") = b;
	register long x2 __asm__("x2") = c;
	register long x3 __asm__("x3") = d;
	register long x4 __asm__("x4") = e;
	register long x5 __asm__("x5") = f;
	__asm__ volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3), "r"(x4), "r"(x5) : "memory", "cc");
	return x0;
}
#define CALL(number, a, b, c, d) call(number, (long)(a), (long)(b), (long)(c), (long)(d), 0, 0)

static void put(const char *s)
{
	size_t n = 0;
	while (s[n])
		n++;
	while (n) {
		long sent = CALL(WRITE, 1, s, n, 0);
		if (sent <= 0)
			return;
		s += sent;
		n -= sent;
	}
}

static _Noreturn void leave(int code)
{
	for (;;)
		CALL(EXIT_GROUP, code, 0, 0, 0);
}

#define CHECK(what)                                      \
	do {                                             \
		if (!(what)) {                           \
			put("wrong: " #what "\n");       \
			leave(1);                        \
		}                                        \
	} while (0)

static void now(const char *what, uintptr_t address)
{
	char hex[] = "0x0000000000000000\n";
	for (int i = 0; i < 16; i++)
		hex[17 - i] = "0123456789abcdef"[address >> (4 * i) & 0xf];
	put(what);
	put(" next at ");
	put(hex);
}

// Hides where a pointer came from, so the compiler cannot reject the access.
static uintptr_t hidden(const volatile void *p)
{
	__asm__("" : "+r"(p));
	return (uintptr_t)p;
}

#define WORD(address) (*(volatile uint32_t *)(address))
#define RET 0xd65f03c0 // the instruction `ret`

__asm__(".text\nreturns: ret\n"); // only a `ret`, in code
void returns(void);
static uint32_t returns_data = RET;
static const uint64_t constant[2] = { RET, RET };

static void read(uintptr_t address)
{
	CHECK(WORD(hidden(&returns_data)) == RET);
	now("read", address);
	(void)WORD(address);
}

static void write(uintptr_t address)
{
	WORD(hidden(&returns_data)) = RET;
	now("write", address);
	WORD(address) = RET;
}

static void run(uintptr_t address)
{
	((void (*)(void))hidden((void *)returns))();
	now("run", address);
	((void (*)(void))address)();
}

// A program must see nothing that the kernel or the program before it left behind.
static void clean(struct saved *s)
{
	for (int i = 0; i < 31; i++)
		CHECK(s->x[i] == 0);
	for (int i = 0; i < 32; i++)
		CHECK(s->v[i][0] == 0 && s->v[i][1] == 0);
	CHECK(s->nzcv == 0 && s->tpidr == 0 && s->fpcr == 0 && s->fpsr == 0);
}

int kept(struct saved *s)
{
	CHECK(s->x0_before == PATTERN(0) && s->x[0] == (uint64_t)-EINVAL);
	CHECK(s->x[8] == MUNMAP);
	for (int i = 1; i < 31; i++)
		CHECK(i == 8 || s->x[i] == PATTERN(i));
	for (int i = 0; i < 32; i++)
		CHECK(s->v[i][0] == PATTERN(i) && s->v[i][1] == PATTERN(i));
	CHECK(s->nzcv == 0x60000000 && s->tpidr == PATTERN(32));
	CHECK(s->fpcr == 1 << 24 && s->fpsr == 0x1f);
	return 1;
}

// Every call that takes a pointer, first with a good one, then with this one.
static void refuse_pointer(long bad)
{
	uint64_t set = 0;
	uint64_t action[4] = { 0 };
	uint64_t stack[3] = { 0, 2, 0 }; // no stack
	CHECK(CALL(WRITE, 1, &set, 0, 0) == 0);
	CHECK(CALL(WRITE, 1, bad, 1, 0) == -EFAULT);
	CHECK(CALL(OPENAT, -100, "/none", 0xa0000, 0) == -ENOENT);
	CHECK(CALL(OPENAT, -100, bad, 0xa0000, 0) == -EFAULT);
	CHECK(CALL(SIGALTSTACK, stack, 0, 0, 0) == 0);
	CHECK(CALL(SIGALTSTACK, bad, 0, 0, 0) == -EFAULT);
	CHECK(CALL(SIGACTION, 10, action, 0, 8) == 0);
	CHECK(CALL(SIGACTION, 10, bad, 0, 8) == -EFAULT);
	CHECK(CALL(SIGPROCMASK, 2, &set, 0, 8) == 0);
	CHECK(CALL(SIGPROCMASK, 2, bad, 0, 8) == -EFAULT);
	CHECK(CALL(SIGPROCMASK, 0, 0, &set, 8) == 0);
	CHECK(CALL(SIGPROCMASK, 0, 0, bad, 8) == -EFAULT);
}

static void bad_pointers(void)
{
	refuse_pointer(CANARY);
	refuse_pointer(KERNEL_CODE);
	refuse_pointer(-8);
	refuse_pointer(UNMAPPED);
	refuse_pointer(8);
	uint64_t word = 0;
	CHECK(CALL(FUTEX, &word, 129, 1, 0) == 0);
	CHECK(CALL(FUTEX, CANARY, 129, 1, 0) == -EFAULT);
	// A length that reaches the kernel's half, or passes the last address.
	CHECK(CALL(WRITE, 1, &word, 1l << 62, 0) == -EFAULT);
	CHECK(CALL(WRITE, 1, &word, -1, 0) == -EFAULT);
	// The kernel can write to these, but the program cannot.
	CHECK(CALL(SIGPROCMASK, 0, 0, constant, 8) == -EFAULT && WORD(hidden(constant)) == RET);
	CHECK(CALL(SIGPROCMASK, 0, 0, returns, 8) == -EFAULT && WORD(hidden((void *)returns)) == RET);
}

// The stack ends where the program's addresses do, so this is only for the kernel.
static void past_the_end(void)
{
	uint64_t set;
	uint64_t last = *(volatile uint64_t *)(END - 8);
	CHECK(CALL(SIGPROCMASK, 0, END - 8, &set, 8) == 0); // blocks more, which is harmless
	CHECK(CALL(SIGPROCMASK, 0, END - 4, 0, 8) == -EFAULT);
	CHECK(CALL(SIGPROCMASK, 0, 0, END - 4, 8) == -EFAULT);
	CHECK(CALL(SIGPROCMASK, 0, END, 0, 8) == -EFAULT);
	CHECK(CALL(SIGALTSTACK, END - 16, 0, 0, 0) == -EFAULT);
	CHECK(CALL(SIGACTION, 10, END - 24, 0, 8) == -EFAULT);
	CHECK(CALL(WRITE, 1, END - 4, 8, 0) == -EFAULT);
	CHECK(CALL(WRITE, 1, END - 4, END, 0) == -EFAULT);
	CHECK(CALL(WRITE, 1, END, 1, 0) == -EFAULT);
	CHECK(CALL(WRITE, 1, END, 0, 0) == 0);
	// A page in the middle that is not there.
	long three = CALL(MMAP, 0, 3 * PAGE, 3, 0x22);
	CHECK(three > 0 && CALL(MUNMAP, three + PAGE, PAGE, 0, 0) == 0);
	CHECK(CALL(WRITE, 1, three, 3 * PAGE, 0) == -EFAULT);
	CHECK(*(volatile uint64_t *)(END - 8) == last);
}

static int all_zero(long address, long size)
{
	for (long at = 0; at < size; at += 8)
		if (*(volatile uint64_t *)(address + at))
			return 0;
	return 1;
}

static void fill(long address, long size)
{
	for (long at = 0; at < size; at += 8)
		*(volatile uint64_t *)(address + at) = PATTERN(0);
}

static void memory(void)
{
	// Memory that the program had before must be clear when it comes back.
	for (int i = 0; i < 3; i++) {
		long two = CALL(MMAP, 0, 2 * PAGE, 3, 0x22);
		CHECK(two > 0 && two % PAGE == 0 && all_zero(two, 2 * PAGE));
		fill(two, 2 * PAGE);
		CHECK(CALL(MADVISE, two, PAGE, 4, 0) == 0);
		CHECK(all_zero(two, PAGE) && !all_zero(two + PAGE, 8));
		CHECK(CALL(MMAP, two, PAGE, 0, 0x32) == two); // no access
		CHECK(CALL(WRITE, 1, two, 1, 0) == -EFAULT);
		CHECK(CALL(MUNMAP, two, 2 * PAGE, 0, 0) == 0);
		CHECK(CALL(WRITE, 1, two + PAGE, 1, 0) == -EFAULT);
	}
	long heap = CALL(BRK, 0, 0, 0, 0);
	CHECK(heap > 0);
	for (int i = 0; i < 2; i++) {
		CHECK(CALL(BRK, heap + 2 * PAGE, 0, 0, 0) == heap + 2 * PAGE);
		CHECK(all_zero((heap + 7) & -8, 2 * PAGE - 8));
		fill((heap + 7) & -8, 2 * PAGE - 8);
		CHECK(CALL(BRK, heap, 0, 0, 0) == heap);
	}
	CHECK(CALL(MMAP, 0, 0, 3, 0x22) == -EINVAL);
	CHECK(CALL(MMAP, 0, 1l << 50, 3, 0x22) == -ENOMEM);
	CHECK(CALL(MMAP, CANARY & -PAGE, PAGE, 3, 0x32) == -ENOMEM);
	CHECK(CALL(MUNMAP, CANARY & -PAGE, PAGE, 0, 0) == -EINVAL);
	CHECK(CALL(MUNMAP, UNMAPPED, 0, 0, 0) == -EINVAL);
	CHECK(CALL(MADVISE, UNMAPPED, PAGE, 4, 0) == -ENOMEM);
	CHECK(CALL(WRITE, 77, "", 0, 0) == -EBADF);
	uint64_t set = 0x100, old = 0;
	CHECK(CALL(SIGPROCMASK, 2, &set, 0, 8) == 0);
	CHECK(CALL(SIGPROCMASK, 1, &set, &old, 8) == 0 && old == 0); // SIGKILL cannot be blocked
	// More calls than the kernel could answer if each used some of its memory.
	for (int i = 0; i < 20000; i++)
		CHECK(CALL(FUTEX, &set, 129, 1, 0) == 0);
}

static int same(const char *a, const char *b)
{
	while (*a && *a == *b)
		a++, b++;
	return *a == *b;
}

// `stack` is what Linux gives a program: the number of arguments, then a pointer
// to each.
_Noreturn void start(struct saved *saved, uint64_t *stack)
{
	const char *name = (const char *)stack[stack[0]];
	int is_known = 1;
#define CASE(case_name) else if (same(name, case_name))
	if (same(name, "clean")) {
		CHECK((uintptr_t)stack % 16 == 0);
		clean(saved);
	}
	CASE("keeps") keeps();
	CASE("bad_pointers") bad_pointers();
	CASE("memory") memory();
	CASE("past_the_end") past_the_end();
	CASE("read_kernel") read(CANARY);
	CASE("write_kernel") write(CANARY);
	CASE("run_kernel") run(KERNEL_CODE);
	CASE("read_device") read(KERNEL_BASE + 0x09000000);
	CASE("read_unmapped_kernel") read(KERNEL_BASE + 0x40600000);
	CASE("read_null") read(0);
	CASE("read_past_the_end") read(END);
	CASE("read_returned") { // memory that the program used, then gave back
		long page = CALL(MMAP, 0, PAGE, 3, 0x22);
		fill(page, PAGE);
		CHECK(CALL(MUNMAP, page, PAGE, 0, 0) == 0);
		read(page);
	}
	CASE("overflow_stack") write(END - 256 * PAGE - 8);
	CASE("write_code") write(hidden((void *)returns));
	CASE("write_constant") write(hidden(constant));
	CASE("run_constant") run(hidden(constant));
	CASE("run_data") run(hidden(&returns_data));
	CASE("run_stack") {
		uint32_t code = RET;
		run(hidden(&code));
	}
	CASE("mask_interrupts") {
		now("mask", 0);
		__asm__ volatile("msr daifset, #2");
	}
	CASE("stop_timer") {
		now("stop", 0);
		__asm__ volatile("msr cntv_ctl_el0, xzr");
	}
	CASE("change_tables") {
		now("change", 0);
		__asm__ volatile("msr ttbr0_el1, xzr");
	}
	CASE("unknown_call") {
		now("call", 172);
		call(172, 1, 2, 3, 4, 5, 6); // getpid
	}
	CASE("unknown_use") { // memory that is writable and runs
		now("call", MMAP);
		call(MMAP, 0, PAGE, 7, 0x22, -1, 0);
	}
	CASE("unknown_longest") { // the longest report the kernel can have to make
		now("call", -1);
		call(-1, -1, -1, -1, -1, -1, -1);
	}
	CASE("endless") {
		now("loop", 0);
		for (;;)
			__asm__ volatile("");
	}
	CASE("endless_calls") { // each asks for more than the kernel sends at once
		long size = 1l << 20;
		long many = CALL(MMAP, 0, size, 3, 0x22);
		CHECK(many > 0);
		for (long i = 0; i < size; i++)
			*(volatile char *)(many + i) = '#';
		for (;;) {
			long sent = CALL(WRITE, 1, many, size, 0);
			CHECK(sent > 0 && sent <= PAGE);
		}
	}
	else is_known = 0;
	CHECK(is_known);
	put("ok\n"); // the ones that must not get here fail on this
	leave(0x100); // the same as 0, because only the low 8 bits count
}
