// The C library functions that Blood's runtime links against, and nothing
// else: the link fails without each one. Blood code cannot stand in for them,
// because the Blood library is the one calling them, and some are variadic C.
// Those the runtime calls in the kernel give the answer a machine with one
// thread, no files, no loader and no virtual memory gives. Those it must never
// call stop the machine with a message that names them.
// docs/research/kernel-runtime.md gives the reason for each.
#include <stdarg.h>
#include <stddef.h>
#include <stdint.h>

void serial_write(const unsigned char *s, size_t n); // main.c
_Noreturn void power_off(void);                     // start.S

// Counts the bytes before the first 0, but never looks past `most`.
static size_t length(const char *s, size_t most)
{
	size_t n = 0;
	while (n < most && s[n])
		n++;
	return n;
}

static _Noreturn void unsupported(const char *name)
{
	static const char what[] = "Blood runtime called ";
	serial_write((const unsigned char *)what, sizeof what - 1);
	serial_write((const unsigned char *)name, length(name, SIZE_MAX));
	serial_write((const unsigned char *)"\n", 1);
	power_off();
}

// Defines `name` to stop the machine. Its real arguments are ignored.
#define NEVER(name)                     \
	void name(void);                \
	void name(void)                 \
	{                               \
		unsupported(#name);     \
	}

// The kernel runs one thread, so one errno is enough.
static int errno_value;

int *__errno_location(void)
{
	return &errno_value;
}

void *memcpy(void *d, const void *s, size_t n)
{
	unsigned char *dp = d;
	const unsigned char *sp = s;
	while (n--)
		*dp++ = *sp++;
	return d;
}

void *memmove(void *d, const void *s, size_t n)
{
	unsigned char *dp = d;
	const unsigned char *sp = s;
	if ((uintptr_t)dp < (uintptr_t)sp) {
		while (n--)
			*dp++ = *sp++;
	} else {
		while (n--)
			dp[n] = sp[n];
	}
	return d;
}

void *memset(void *d, int c, size_t n)
{
	unsigned char *dp = d;
	while (n--)
		*dp++ = (unsigned char)c;
	return d;
}

// There is no dynamic loader, so no symbol is ever found.
void *dlsym(void *handle, const char *name)
{
	(void)handle;
	(void)name;
	return 0;
}

// No loader hands the kernel an auxiliary vector, so every entry is absent but
// AT_SECURE (23): nobody started the kernel with more rights than their own.
unsigned long getauxval(unsigned long type)
{
	if (type != 23)
		errno_value = 2; // ENOENT
	return 0;
}

// There is no file system, so no file can be opened.
int open(const char *path, int flags, ...)
{
	(void)path;
	(void)flags;
	errno_value = 2; // ENOENT
	return -1;
}

// The runtime calls only futex (98) here. With one thread nobody is ever
// waiting, so a wake wakes nobody, and a wait could never end.
long syscall(long number, ...)
{
	if (number != 98)
		unsupported("syscall other than futex");
	va_list args;
	va_start(args, number);
	unsigned *word = va_arg(args, unsigned *);
	int op = va_arg(args, int) & ~128; // without FUTEX_PRIVATE_FLAG
	unsigned expected = va_arg(args, unsigned);
	va_end(args);
	if ((uintptr_t)word % 4 != 0)
		unsupported("futex on a misaligned address");
	if (op == 1) // FUTEX_WAKE
		return 0;
	if (op == 0 && *word != expected) { // FUTEX_WAIT
		errno_value = 11; // EAGAIN
		return -1;
	}
	unsupported(op == 0 ? "futex wait" : "futex with an unknown operation");
}

// The runtime uses a thread key only so that the key's destructor runs when a
// thread exits. The kernel's one thread never exits, and nothing reads the key
// back (there is no pthread_getspecific), so no value needs keeping.
int pthread_key_create(unsigned *key, void (*destructor)(void *))
{
	(void)destructor;
	*key = 0;
	return 0;
}

int pthread_setspecific(unsigned key, const void *value)
{
	(void)key;
	(void)value;
	return 0;
}

// The heap hands out memory in order and never takes it back. It lives in
// .bss, so start.S has already cleared it.
static unsigned char heap[64 << 10] __attribute__((aligned(16)));
static size_t heap_used;

void *malloc(size_t n)
{
	size_t start = (heap_used + 15) & ~(size_t)15;
	if (n == 0) // so that no two results are the same
		n = 1;
	if (n > sizeof heap - start) {
		errno_value = 12; // ENOMEM
		return 0;
	}
	heap_used = start + n;
	return heap + start;
}

// The kernel has no virtual memory to hand out yet, so every mapping is refused.
// Blood's runtime then allocates with malloc instead.
void *mmap(void *addr, size_t length, int prot, int flags, int fd, long offset)
{
	(void)addr;
	(void)length;
	(void)prot;
	(void)flags;
	(void)fd;
	(void)offset;
	errno_value = 12; // ENOMEM
	return (void *)-1; // MAP_FAILED
}

// Blood's trap handler formats its message with this, using only %s, %.*s,
// %d and %llu. Anything else stops the machine. It is C because Blood cannot
// define a variadic C function.
struct out {
	char *at;
	size_t room; // bytes that may still be written, keeping one for the 0
	int length;  // bytes the whole message needs
};

static void emit(struct out *o, const char *s, size_t n)
{
	for (size_t i = 0; i < n; i++) {
		if (o->room) {
			*o->at++ = s[i];
			o->room--;
		}
		o->length++;
	}
}

static void emit_decimal(struct out *o, unsigned long long v, int negative)
{
	char digits[21];
	int i = sizeof digits;
	do
		digits[--i] = (char)('0' + v % 10);
	while (v /= 10);
	if (negative)
		emit(o, "-", 1);
	emit(o, digits + i, sizeof digits - i);
}

int snprintf(char *buffer, size_t size, const char *format, ...)
{
	struct out o = {buffer, size ? size - 1 : 0, 0};
	va_list args;
	va_start(args, format);
	for (const char *f = format; *f; f++) {
		if (*f != '%') {
			emit(&o, f, 1);
		} else if (f[1] == 's') {
			const char *s = va_arg(args, const char *);
			emit(&o, s, length(s, SIZE_MAX));
			f += 1;
		} else if (f[1] == '.' && f[2] == '*' && f[3] == 's') {
			int n = va_arg(args, int);
			const char *s = va_arg(args, const char *);
			emit(&o, s, length(s, n < 0 ? SIZE_MAX : (size_t)n));
			f += 3;
		} else if (f[1] == 'd') {
			int v = va_arg(args, int);
			emit_decimal(&o, v < 0 ? 0ull - (unsigned long long)v : (unsigned long long)v, v < 0);
			f += 1;
		} else if (f[1] == 'l' && f[2] == 'l' && f[3] == 'u') {
			emit_decimal(&o, va_arg(args, unsigned long long), 0);
			f += 3;
		} else {
			unsupported("snprintf with an unknown format");
		}
	}
	va_end(args);
	if (size)
		*o.at = 0;
	return o.length;
}

static char *empty_env[] = {0};
char **environ = empty_env;

// Called only by code the kernel never runs, as far as the boot and the panic
// test show.
NEVER(_exit)
NEVER(atexit)
NEVER(calloc)
NEVER(close)
NEVER(dprintf)
NEVER(fcntl)
NEVER(free)
NEVER(fstat)
NEVER(getpagesize)
NEVER(getpid)
NEVER(getppid)
NEVER(madvise)
NEVER(mprotect)
NEVER(munmap)
NEVER(posix_memalign)
NEVER(pthread_atfork)
NEVER(pthread_self)
NEVER(read)
NEVER(realloc)
NEVER(sched_yield)
NEVER(write)
