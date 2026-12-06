/* Unit tests for split_line (step 03). Built by tests/run.sh with
 * -DSHELL_TEST so shell.c's own main() is left out. */
#include <stdio.h>
#include <string.h>

int split_line(char *line, char **argv, int max_args);

static int failures = 0;

static void check(const char *name, const char *input, int want_n,
                  const char *const *want)
{
    char buf[1024];
    char *argv[8];
    strncpy(buf, input, sizeof buf - 1);
    buf[sizeof buf - 1] = '\0';
    for (int i = 0; i < 8; i++) argv[i] = (char *)"(untouched)";

    int n = split_line(buf, argv, 8);
    int ok = (n == want_n) && argv[n] == NULL;
    for (int i = 0; ok && i < want_n; i++)
        ok = argv[i] != NULL && strcmp(argv[i], want[i]) == 0;

    if (ok) {
        printf("  ok    %s\n", name);
    } else {
        failures++;
        printf("  FAIL  %s: input \"%s\" gave %d word(s):", name, input, n);
        for (int i = 0; i < n && i < 8; i++) printf(" [%s]", argv[i] ? argv[i] : "NULL");
        printf("%s\n", (n >= 0 && n < 8 && argv[n] == NULL) ? "" : "  (argv[n] is not NULL)");
    }
}

int main(void)
{
    const char *a[] = {"ls", "-l", "/tmp"};
    check("three words", "ls -l /tmp\n", 3, a);
    const char *b[] = {"echo", "hi"};
    check("extra spaces", "   echo    hi   \n", 2, b);
    const char *c[] = {"a", "b"};
    check("tabs count as spaces", "\ta\t\tb\n", 2, c);
    check("empty line", "\n", 0, NULL);
    check("only spaces", "     \n", 0, NULL);
    const char *d[] = {"1", "2", "3", "4", "5", "6", "7"};
    check("too many words stops at max_args-1", "1 2 3 4 5 6 7 8 9 10\n", 7, d);
    return failures == 0 ? 0 : 1;
}
