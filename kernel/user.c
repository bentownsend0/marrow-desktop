// Runs a program at EL0, in the user half of the address space. Blood decides:
// blood/program.blood loads the file and blood/calls.blood answers its system
// calls. C, because this needs system registers, the TLB and the caches.

#include <stddef.h>
#include <stdint.h>

#define PAGE 4096ul
#define ENTRIES (PAGE / 8) // in one table
#define BLOCKS 8           // of 2 MiB, see user_memory in kernel.ld
#define PAGES (BLOCKS * ENTRIES)

// After x0 to x30. user_run.S and blood/program.blood have the same numbers.
enum { SP = 31, PC, FLAGS, TLS, ESR, FAR, REGISTERS };

extern uint8_t user_memory[]; // kernel.ld

uint64_t user_run(uint64_t *registers); // user_run.S
void user_clear_vectors(void);          // user_run.S
uint64_t milliseconds(void);            // timer.c
void put_str(const char *s);            // main.c
void stop_if_blood_failed(void);        // main.c
void put_exception(const char *start, uint64_t vector, uint64_t esr, uint64_t elr, uint64_t far); // main.c

// Blood code. Each pointer comes with its number of items.
uint64_t program_load(const uint8_t *file, size_t file_size, const char *name, size_t name_size,
		      uint64_t seed, uint64_t *pages, size_t page_count, uint8_t *memory,
		      size_t memory_size, uint64_t *state, size_t state_size,
		      uint64_t *registers, size_t register_count);
uint64_t program_call(uint64_t *registers, size_t register_count, uint64_t *pages,
		      size_t page_count, uint8_t *memory, size_t memory_size,
		      uint64_t *state, size_t state_size);

#define TABLE static __attribute__((aligned(4096))) uint64_t
TABLE level1[ENTRIES];
TABLE level2[ENTRIES];
TABLE pages[PAGES]; // level 3, filled by Blood

uint64_t program_interrupts; // that arrived while the latest program itself ran

#define READ(reg) ({ uint64_t v_; __asm__ volatile("mrs %0, " reg : "=r"(v_)); v_; })
#define WRITE(reg, value) __asm__ volatile("msr " reg ", %0" : : "r"((uint64_t)(value)))
// The compiler may otherwise move writes to memory past these.
#define SYNC(code) __asm__ volatile(code : : : "memory")
#define EPD0 (1ul << 7) // in TCR_EL1: the user half is empty

static uint64_t physical(const void *p)
{
	return (uintptr_t)p - KERNEL_BASE;
}

// The CPU may fetch instructions from RAM and not see what is still in the data
// cache, or keep old ones.
static void sync_code(void)
{
	uint64_t line = 4ul << (READ("ctr_el0") >> 16 & 0xf);
	for (size_t i = 0; i < PAGES; i++) {
		if (!(pages[i] & 1) || pages[i] & 1ul << 54)
			continue; // empty, or never run
		for (size_t at = 0; at < PAGE; at += line)
			__asm__ volatile("dc cvau, %0" : : "r"(user_memory + i * PAGE + at) : "memory");
	}
	SYNC("dsb ish\n\tic iallu\n\tdsb ish\n\tisb");
}

static void open_user_half(void)
{
	level1[0] = physical(level2) | 3;
	for (size_t i = 0; i < BLOCKS; i++)
		level2[i] = physical(pages + i * ENTRIES) | 3;
	// None of these is known after reset. A program gets no timer, counter,
	// performance or debug registers.
	WRITE("cntkctl_el1", 0);
	WRITE("pmuserenr_el0", 0);
	WRITE("mdscr_el1", 1 << 12);
	WRITE("tpidrro_el0", 0);
	WRITE("cpacr_el1", 3 << 20); // floating point and SIMD, which the kernel never uses
	SYNC("isb");
	user_clear_vectors();
	WRITE("ttbr0_el1", physical(level1));
	SYNC("isb"); // or the CPU could look at the old table once this half is open
	WRITE("tcr_el1", READ("tcr_el1") & ~EPD0); // user_run drops the old TLB entries
}

static void close_user_half(void)
{
	WRITE("tcr_el1", READ("tcr_el1") | EPD0);
	WRITE("cpacr_el1", 0);
	SYNC("isb\n\ttlbi vmalle1\n\tdsb nsh\n\tisb");
}

// Returns when the program has exited or was stopped, which is printed either way.
// It is stopped when it has run for `limit` ms, counting its system calls.
void run_program(const uint8_t *file, size_t size, const char *name, uint64_t limit)
{
	uint64_t registers[REGISTERS];
	uint64_t state[4] = { physical(user_memory) };
	size_t name_size = 0;
	while (name[name_size])
		name_size++;
	uint64_t loaded = program_load(file, size, name, name_size, READ("cntvct_el0"),
				       pages, PAGES, user_memory, PAGES * PAGE,
				       state, 4, registers, REGISTERS);
	stop_if_blood_failed();
	if (!loaded)
		return;
	sync_code();
	registers[FLAGS] = 0x240; // EL0, with interrupts and system errors on
	open_user_half();
	program_interrupts = 0;
	uint64_t end = milliseconds() + limit;
	for (;;) {
		// After each call and each interrupt, which the timer makes every 10 ms.
		if (milliseconds() >= end) {
			put_str("The program was stopped: it ran for too long\n");
			break;
		}
		uint64_t vector = user_run(registers);
		if (vector == 9) { // the kernel took the interrupt when user_run let it in
			program_interrupts++;
			continue;
		}
		if ((registers[ESR] >> 26 & 0x3f) != 0x15) { // not a system call
			put_exception("The program was stopped: ", vector, registers[ESR],
				      registers[PC], registers[FAR]);
			break;
		}
		uint64_t next = program_call(registers, REGISTERS, pages, PAGES, user_memory,
					     PAGES * PAGE, state, 4);
		stop_if_blood_failed();
		if (next != 1)
			break;
	}
	close_user_half();
}
