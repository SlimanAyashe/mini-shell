# mini-shell

A small Unix shell written in C (C17, POSIX). Built to learn how a shell works: processes, file descriptors, pipes and signals.

## Features
- Runs programs found on `PATH` (`ls -l`, `echo hi`)
- Built-ins: `cd` (no argument goes to `$HOME`) and `exit`
- Redirection: `cmd > file` (truncates) and `cmd < file`
- One pipe: `cmd1 | cmd2` (redirection works on either side)
- Ctrl+C stops the running command, not the shell
- Errors go to stderr; a program that cannot be started exits with status 127

Not supported: more than one `|` per line, quoting, `>>`, `2>`, `;`, `&&`, background jobs (`&`), variables, globbing, history.

## Build and test
```
make              # build ./shell
make test         # run all tests (needs bash; step 10 also needs valgrind)
make test STEP=4  # run one step
./shell
```
Compiled with `-std=c17 -Wall -Wextra`, no warnings.

## How it works
The shell reads a line with `getline`, splits it into words, and runs a built-in directly if the first word is `cd` or `exit`. Otherwise it calls `fork()`. The child applies any `<` / `>` redirections by `open()`ing the file and using `dup2()` to put it on stdin or stdout, then calls `execvp()`. The parent calls `waitpid()` until the child finishes. For `a | b` the shell calls `pipe()` and forks two children: the left one `dup2`s the write end onto stdout, the right one `dup2`s the read end onto stdin, both close their copies of the pipe fds, and the parent closes its copies and waits for both. The shell sets SIGINT to ignored once at startup; each child resets it to the default before `exec`, so Ctrl+C kills the command but not the shell.
