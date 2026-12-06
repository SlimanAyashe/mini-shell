# make            build ./shell
# make test       run every step's tests
# make test STEP=4  run only step 4's tests
# make clean      delete build output

CC      = gcc
CFLAGS  = -std=c17 -Wall -Wextra -g

shell: shell.c
	$(CC) $(CFLAGS) -o shell shell.c

test: shell
	@bash tests/run.sh $(STEP)

clean:
	rm -f shell tests/test_split

.PHONY: test clean
