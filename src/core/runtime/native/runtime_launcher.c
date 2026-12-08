/**
 * Android 宿主监督 AP 进程组；stdin 关闭或宿主死亡时回收整个组。
 * Android-side AP process-group supervisor; EOF or host death reaps the group.
 */
#include <errno.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/prctl.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

static volatile sig_atomic_t stopping = 0;
static void stop(int signal_number) { (void)signal_number; stopping = 1; }

int main(int argc, char** argv) {
    if (argc < 2) return 64;
    const pid_t parent = getppid();
    signal(SIGTERM, stop);
    signal(SIGINT, stop);
    if (prctl(PR_SET_PDEATHSIG, SIGTERM) != 0 || parent == 1 || getppid() != parent) return 70;
    const pid_t child = fork();
    if (child < 0) return 71;
    if (child == 0) {
        signal(SIGTERM, SIG_DFL);
        signal(SIGINT, SIG_DFL);
        if (setpgid(0, 0) != 0) _exit(71);
        execv(argv[1], argv + 1);
        _exit(127);
    }
    setpgid(child, child);
    int status = 0;
    while (!stopping) {
        const pid_t result = waitpid(child, &status, WNOHANG);
        if (result == child) {
            kill(-child, SIGTERM);
            return WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status);
        }
        struct pollfd input = {STDIN_FILENO, POLLIN | POLLHUP, 0};
        if (poll(&input, 1, 200) > 0) {
            char buffer[64];
            if ((input.revents & (POLLHUP | POLLERR)) ||
                ((input.revents & POLLIN) && read(STDIN_FILENO, buffer, sizeof(buffer)) <= 0)) break;
        }
    }
    /* 先让 AP 主进程完成自己的存储与 worker 收尾，再回收整个组。 */
    kill(child, SIGTERM);
    for (int attempt = 0; attempt < 25; ++attempt) {
        if (waitpid(child, &status, WNOHANG) == child) {
            kill(-child, SIGTERM);
            usleep(200000);
            kill(-child, SIGKILL);
            return 0;
        }
        usleep(200000);
    }
    kill(-child, SIGKILL);
    while (waitpid(child, &status, 0) < 0 && errno == EINTR) {}
    return 0;
}
