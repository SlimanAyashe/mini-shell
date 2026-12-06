/*
 * mini-shell: a small Unix shell, written by Sliman.
 *
 * Build:      make
 * Run:        ./shell
 * Test:       make test            (all steps)
 *             make test STEP=4     (one step)
 *
 * The guide (01-mini-shell.html) tells you which function to write in
 * each step. Every function below is an empty stub so the file compiles
 * from day one. Replace the stubs one step at a time.
 */
#define _POSIX_C_SOURCE 200809L
/* Turns on POSIX functions like getline() and strtok() under -std=c17.
 * Must stay the first line before any #include. */
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <unistd.h>

#define MAX_ARGS 64 /* most words one command line can have (incl. NULL) */

/* ------------------------------------------------------------------ */
/* Step 03: split a line into words                                    */
/* ------------------------------------------------------------------ */
/*
 * Splits `line` on spaces, tabs and newlines. Fills argv[0..n-1] with
 * pointers to the words, sets argv[n] = NULL, and returns n.
 * Never writes more than max_args entries (including the NULL).
 */
int split_line(char *line, char **argv, int max_args)
{
    char* w =strtok(line, " \t\n");
    int counter = 0;
    while(w!= NULL)
    {   
        if (counter>=max_args-1) {
            break;
        }
        argv[counter++]=w;
        w=strtok(NULL," \t\n" );
    }
    argv[counter] = NULL;
    return counter;
}

/* ------------------------------------------------------------------ */
/* Step 06: built-in commands (cd, exit)                               */
/* ------------------------------------------------------------------ */
/*
 * Returns:  0  argv[0] is not a built-in (main should run a program)
 *           1  it was a built-in and is done
 *          -1  the user typed `exit` (main should leave the loop)
 */
int run_builtin(char **argv)
{
    char* command = argv[0];
    if(strcmp(command, "exit") == 0)
        return -1;
    if(strcmp(command, "cd") == 0)
    {
        if(argv[1]==NULL){
            char* home = getenv("HOME");
            if(home == NULL)
                fprintf(stderr,"cd: HOME not set\n");
            else if(chdir(home)==-1){
                fprintf(stderr,"cd: %s: %s\n",home,strerror(errno));
            }
        }
        else if (argv[2]!=NULL)
            fprintf(stderr,"cd: too many arguments\n");
        else
            if(chdir(argv[1]) == -1)
            {
                fprintf(stderr,"cd: %s: %s\n",argv[1],strerror(errno));
            }
        return 1;
    }
    return 0;
}

/* ------------------------------------------------------------------ */
/* Step 07: redirection (< file, > file)                               */
/* ------------------------------------------------------------------ */
/*
 * Called in the CHILD, before exec. Finds "<" file and ">" file in argv,
 * connects stdin/stdout to those files, and removes the "<"/">" and the
 * file names from argv. Returns 0 on success, -1 on error.
 */
int apply_redirects(char **argv)
{
    
    int start = 0 ,end = 0;
    while(argv[end] != NULL)
    {
        if(strcmp(argv[end], ">")==0)
        {
            if(argv[end+1]==NULL)
            {
                fprintf(stderr,"syntax error near unexpected token `newline'\n");
                return -1;
            }
            int fd =open(argv[end+1],O_WRONLY|O_CREAT|O_TRUNC, 0644);
            if(fd < 0)
            {
                fprintf(stderr,"mini-shell: %s: %s\n",argv[end+1],strerror(errno));
                return -1;
            }
            dup2(fd,STDOUT_FILENO);
            end+=2;
            
            close(fd);
        }

        else if(strcmp(argv[end], "<")==0)
        {
            if(argv[end+1]==NULL)
            {
                fprintf(stderr,"syntax error near unexpected token `newline'\n");
                return -1;
            }
            int fd =open(argv[end+1],O_RDONLY);
            if(fd < 0)
            {
                fprintf(stderr,"mini-shell: %s: %s\n",argv[end+1],strerror(errno));
                return -1;
            }
            dup2(fd,STDIN_FILENO);
            end+=2;
            close(fd);
        }
        else{
            if(start != end)
                argv[start] = argv[end];
            start++;
            end++;
        }
        


    }
    argv[start] = NULL;
    return 0;
}

/* ------------------------------------------------------------------ */
/* Steps 04-05: run one program                                        */
/* ------------------------------------------------------------------ */
/* Runs in a child: redirects, then exec. Never returns. */
static void exec_in_child(char **argv)
{
    signal(SIGINT,SIG_DFL);
    if(apply_redirects(argv) == -1)
        exit(1);
    execvp(argv[0],argv);
    fprintf(stderr,"mini-shell: %s: %s\n",argv[0],strerror(errno));
    exit(127);
}

/*
 * Runs argv as a new process and waits until it finishes.
 */
void run_command(char **argv)
{
    pid_t pid = fork();
    if(pid==0)
        exec_in_child(argv);
    else if (pid>0) {
        waitpid(pid, NULL, 0);
        return;
    }
    else
    {
        perror("fork");
        return;
    }
}

/* ------------------------------------------------------------------ */
/* Step 08: pipes (left | right)                                       */
/* ------------------------------------------------------------------ */
/* Returns the index of "|" in argv, or -1 if there is none. */
int find_pipe(char **argv)
{
    int i = 0;
    while (argv[i]!=NULL) {
        if (strcmp(argv[i],"|")==0)
            return i;
        i++;
    }
    return -1;
}

/* Runs `left` and `right` at the same time, left's stdout -> right's stdin. */
void run_pipeline(char **left, char **right)
{
    int p[2];
    if(pipe(p) == -1)
    {
        perror("pipe");
        return;
    }
    pid_t pid_l = fork();
    if(pid_l == 0)
    {
        dup2(p[1],STDOUT_FILENO );
        close(p[0]);
        close(p[1]);
        exec_in_child(left);
    }
    if(pid_l == -1)
    {
        perror("fork");
        close(p[0]);
        close(p[1]);
        return;
    }

    pid_t pid_r= fork();
    if(pid_r == 0)
    {
        dup2(p[0],STDIN_FILENO );
        close(p[0]);
        close(p[1]);
        exec_in_child(right);
    }
    if(pid_r == -1)
        perror("fork");
    close(p[0]);
    close(p[1]);
    waitpid(pid_l, NULL, 0);
    if(pid_r != -1)
        waitpid(pid_r, NULL, 0);
}

/* ------------------------------------------------------------------ */
/* Step 02: the main loop                                              */
/* ------------------------------------------------------------------ */
/* SHELL_TEST is defined only when the unit tests compile this file:
 * they bring their own main(), so this one must disappear. */
#ifndef SHELL_TEST
int main(void)
{
    char* argv[MAX_ARGS];
    char* line = NULL;
    size_t cap = 0;
    ssize_t n = 0;
    int interactive = isatty(STDIN_FILENO);
    signal(SIGINT, SIG_IGN);
    while(1)
    {
        if(interactive)
        {
            printf("mini-shell$ ");
            fflush(stdout);
        }
        n = getline(&line, &cap, stdin);
        if(n == -1)
            break;
        int argc = split_line(line, argv, MAX_ARGS);
        if(argc == 0 )
        {
            continue;
        }
        int is_builtin =run_builtin(argv);
        if( is_builtin == -1)
        {
            break;
        }
        if( is_builtin == 1)
        {
            continue;
        }
        int pipe_index = find_pipe(argv);
        if ( pipe_index != -1) {
            argv[pipe_index] = NULL;
            run_pipeline(argv, &argv[pipe_index+1]);
        }
        else {
            run_command(argv);
        }
    }
    free(line);
    return 0;
}
#endif