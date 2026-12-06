# mini-shell

A small Unix shell written in C. *(Fill this in at step 10.)*

## Features
- [ ] Runs programs (`ls -l`, `echo hi`)
- [ ] Built-ins: `cd`, `exit`
- [ ] Redirection: `cmd > file`, `cmd < file`
- [ ] Pipes: `cmd1 | cmd2`
- [ ] Ctrl+C stops the running command, not the shell

## Build and test
```
make            # build ./shell
make test       # run all tests
make test STEP=4
```

## How it works
*(One paragraph: fork/exec/wait, dup2 for redirection, pipe() between two children, SIGINT.)*
