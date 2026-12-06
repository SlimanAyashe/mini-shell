#!/usr/bin/env bash
# Test runner for mini-shell. Usage: bash tests/run.sh [STEP]
# Each step's tests feed commands to ./shell on stdin and check what comes out.

cd "$(dirname "$0")/.." || exit 1
ONLY="$1"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT

GREEN=$'\e[32m'; RED=$'\e[31m'; DIM=$'\e[2m'; BOLD=$'\e[1m'; RESET=$'\e[0m'
step_failed=0

ok()   { printf "  ${GREEN}ok${RESET}    %s\n" "$1"; }
fail() { printf "  ${RED}FAIL${RESET}  %s\n" "$1"; [ -n "$2" ] && printf "        ${DIM}%s${RESET}\n" "$2"; step_failed=1; }

# run_shell "INPUT LINES"  -> fills $OUT, $ERR, $CODE (124 = timed out)
run_shell() {
    printf '%b' "$1" | timeout 3 ./shell > "$T/out" 2> "$T/err"
    CODE=$?
    OUT="$(cat "$T/out")"
    ERR="$(cat "$T/err")"
}

# expect NAME WANTED  (compares $OUT exactly)
expect() {
    if [ "$CODE" = 124 ]; then
        fail "$1" "the shell did not finish within 3 s (stuck waiting for input or a child?)"
    elif [ "$OUT" = "$2" ]; then
        ok "$1"
    else
        fail "$1" "wanted stdout: $(printf '%q' "$2")   got: $(printf '%q' "$OUT")"
    fi
}

# A helper program: sleeps a little, then prints its argument.
cat > "$T/slow" <<'EOF'
#!/bin/sh
sleep 0.3
echo "$1"
EOF
chmod +x "$T/slow"

# ------------------------------------------------------------------------
step1() {
    if gcc -std=c17 -Wall -Wextra -Werror -o "$T/shell_werror" shell.c 2> "$T/cc"; then
        ok "compiles with -Wall -Wextra and zero warnings"
    else
        fail "compiles with -Wall -Wextra and zero warnings" "$(head -3 "$T/cc")"
    fi
}

step2() {
    trap '' PIPE
    mkfifo "$T/f2"
    ./shell < "$T/f2" > "$T/out" 2> "$T/err" &
    SH=$!
    exec 4<> "$T/f2"
    printf '\n   \n' >&4
    sleep 0.5
    if kill -0 "$SH" 2>/dev/null; then ok "keeps waiting for the next line (does not quit early)"
    else fail "keeps waiting for the next line (does not quit early)" "the shell ended while input was still open: is there a loop around getline?"; fi
    exec 4>&-
    for _ in $(seq 20); do kill -0 "$SH" 2>/dev/null || break; sleep 0.1; done
    if kill -0 "$SH" 2>/dev/null; then
        kill -9 "$SH" 2>/dev/null; wait "$SH" 2>/dev/null
        fail "exits at end of input (Ctrl+D)" "still running 2 s after input ended: check getline's return value"
    else
        wait "$SH"; code=$?
        if [ "$code" = 0 ]; then ok "exits with status 0 at end of input (Ctrl+D)"
        else fail "exits with status 0 at end of input (Ctrl+D)" "exit status was $code"; fi
    fi
    if [ -z "$(cat "$T/out")" ]; then ok "prints no prompt when input is not a keyboard (isatty)"
    else fail "prints no prompt when input is not a keyboard (isatty)" "stdout was: $(printf '%q' "$(cat "$T/out")")"; fi
    trap - PIPE
}

step3() {
    if gcc -std=c17 -Wall -Wextra -g -DSHELL_TEST -o tests/test_split shell.c tests/test_split.c 2> "$T/cc"; then
        if ./tests/test_split; then :; else step_failed=1; fi
    else
        fail "unit tests compile" "$(head -3 "$T/cc")"
    fi
}

step4() {
    run_shell "echo hello\n";               expect "runs: echo hello" "hello"
    run_shell "echo a\necho b\n";           expect "runs two commands in order" $'a\nb'
    run_shell "$T/slow first\necho second\n"; expect "waits for each command before reading the next" $'first\nsecond'
    run_shell "ls /\n"
    if [[ "$OUT" == *bin* ]]; then ok "runs: ls /"; else fail "runs: ls /" "no 'bin' in the output"; fi
}

step5() {
    run_shell "nosuchcommand_xyz\necho after\n"
    if [ "$OUT" = "after" ]; then ok "unknown command: the shell keeps going, and only once"
    elif [ "$OUT" = $'after\nafter' ]; then fail "unknown command: the shell keeps going, and only once" "'after' printed twice: the child kept running your loop after exec failed. What must a child do when exec fails?"
    else fail "unknown command: the shell keeps going, and only once" "stdout: $(printf '%q' "$OUT")"; fi
    if [[ "$ERR" == *nosuchcommand_xyz* ]]; then ok "error message on stderr names the command"
    else fail "error message on stderr names the command" "stderr: $(printf '%q' "$ERR")"; fi
}

step6() {
    run_shell "cd /tmp\npwd\n";              expect "cd /tmp, then pwd" "/tmp"
    run_shell "cd\npwd\n";                   expect "cd with no argument goes to \$HOME" "$HOME"
    run_shell "cd /no/such/dir\necho still here\n"; expect "cd to a bad folder: error, shell keeps going" "still here"
    if [ -n "$ERR" ]; then ok "cd error goes to stderr"; else fail "cd error goes to stderr" "stderr was empty"; fi
    run_shell "echo before\nexit\necho should not run\n"
    if [ "$OUT" = "before" ] && [ "$CODE" = 0 ]; then ok "exit stops the shell with status 0"
    else fail "exit stops the shell with status 0" "stdout: $(printf '%q' "$OUT"), status $CODE"; fi
}

step7() {
    run_shell "echo hi > $T/out.txt\ncat $T/out.txt\n"; expect "echo hi > file" "hi"
    run_shell "echo a very long line > $T/o2.txt\necho x > $T/o2.txt\ncat $T/o2.txt\n"; expect "> replaces the old content (truncate)" "x"
    printf 'one\ntwo\nthree\n' > "$T/in.txt"
    run_shell "wc -l < $T/in.txt\n"
    if [ "$(echo "$OUT" | tr -d ' ')" = "3" ]; then ok "wc -l < file"; else fail "wc -l < file" "stdout: $(printf '%q' "$OUT")"; fi
    run_shell "sort < $T/in.txt > $T/sorted.txt\ncat $T/sorted.txt\n"; expect "both: sort < in > out" $'one\nthree\ntwo'
    run_shell "cat < $T/missing.txt\necho still here\n"; expect "missing input file: error, shell keeps going" "still here"
}

step8() {
    run_shell "echo a b c | wc -w\n"
    if [ "$CODE" = 124 ]; then fail "echo a b c | wc -w" "hung: some process still holds a pipe end open, so wc never sees end-of-file"
    elif [ "$(echo "$OUT" | tr -d ' ')" = "3" ]; then ok "echo a b c | wc -w"
    else fail "echo a b c | wc -w" "stdout: $(printf '%q' "$OUT")"; fi
    printf 'b\na\nc\n' > "$T/abc.txt"
    run_shell "cat $T/abc.txt | sort\necho done\n"; expect "a pipe, then a normal command" $'a\nb\nc\ndone'
    run_shell "sort < $T/abc.txt | head -1\n"; expect "redirection inside a pipe" "a"
}

step9() {
    trap '' PIPE
    mkfifo "$T/fifo"
    # background jobs in scripts start with SIGINT ignored; reset it so the test is real
    env --default-signal=INT ./shell < "$T/fifo" > "$T/out" 2> "$T/err" &
    SH=$!
    exec 3<> "$T/fifo"
    printf 'sleep 5\n' >&3
    sleep 0.5
    start=$(date +%s)
    pkill -INT -P "$SH" 2>/dev/null   # Ctrl+C reaches the child...
    kill -INT "$SH" 2>/dev/null       # ...and the shell itself
    printf 'echo alive\n' >&3
    exec 3>&-
    for _ in $(seq 30); do kill -0 "$SH" 2>/dev/null || break; sleep 0.1; done
    took=$(( $(date +%s) - start ))
    kill -9 "$SH" 2>/dev/null; wait "$SH" 2>/dev/null
    if [ "$(cat "$T/out")" = "alive" ]; then ok "Ctrl+C does not kill the shell"
    else fail "Ctrl+C does not kill the shell" "the shell did not print 'alive' after Ctrl+C"; fi
    if [ "$took" -le 2 ]; then ok "Ctrl+C kills the running command (sleep 5)"
    else fail "Ctrl+C kills the running command (sleep 5)" "it took ${took}s: the child is ignoring SIGINT too"; fi

    # Ctrl+C while the shell is idle at the prompt
    mkfifo "$T/fifo2"
    env --default-signal=INT ./shell < "$T/fifo2" > "$T/out2" 2> /dev/null &
    SH=$!
    exec 3<> "$T/fifo2"
    sleep 0.4
    kill -INT "$SH" 2>/dev/null
    sleep 0.3
    printf 'echo alive\n' >&3
    exec 3>&-
    for _ in $(seq 20); do kill -0 "$SH" 2>/dev/null || break; sleep 0.1; done
    kill -9 "$SH" 2>/dev/null; wait "$SH" 2>/dev/null
    if [ "$(cat "$T/out2")" = "alive" ]; then ok "Ctrl+C at an empty prompt: the shell keeps going"
    else fail "Ctrl+C at an empty prompt: the shell keeps going" "the shell stopped reading after Ctrl+C: what did getline return?"; fi
    trap - PIPE
}

step10() {
    if ! command -v valgrind > /dev/null; then
        fail "no memory leaks (valgrind)" "valgrind is not installed: sudo apt install valgrind"; return
    fi
    printf 'echo a\nls / | wc -l\ncd /tmp\necho b > %s/v.txt\nnosuch_cmd\n' "$T" \
        | valgrind --leak-check=full --errors-for-leak-kinds=definite --error-exitcode=9 \
                   --log-file="$T/vg" ./shell > "$T/vgout" 2>&1
    code=$?
    if [ "$(head -1 "$T/vgout")" != "a" ]; then
        fail "no memory leaks (valgrind)" "finish steps 02-09 first: the shell didn't run the test commands"
    elif [ $code = 9 ] || grep -q "definitely lost: [1-9]" "$T/vg"; then
        fail "no memory leaks (valgrind)" "$(grep -E 'definitely lost|Invalid' "$T/vg" | head -2)"
    else ok "no memory leaks (valgrind)"; fi
}

# ------------------------------------------------------------------------
NAMES=( "" "builds cleanly" "the main loop" "split_line" "fork + exec + wait"
        "unknown commands" "built-ins: cd, exit" "redirection" "pipes" "Ctrl+C" "polish" )

if [ -n "$ONLY" ]; then STEPS="$ONLY"; else STEPS="1 2 3 4 5 6 7 8 9 10"; fi
passed=0; total=0
for s in $STEPS; do
    printf "${BOLD}Step %02d · %s${RESET}\n" "$s" "${NAMES[$s]}"
    step_failed=0
    "step$s"
    total=$((total+1))
    [ "$step_failed" = 0 ] && passed=$((passed+1))
done
echo
printf "${BOLD}%d / %d steps pass${RESET}\n" "$passed" "$total"
[ "$passed" = "$total" ]
