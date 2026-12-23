// Included by main.c when TEST names a function here, which then runs instead of
// Blood. test.sh checks what it prints.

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
static void c_library(void)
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
