// phonelog SECONDS runs on the phone. It prints the system log: first the lines that are still in
// memory, then new lines for SECONDS (default 10). It works over Wi-Fi SSH, where the USB log
// tools of the Mac cannot go.
#import <signal.h>
#import <sys/socket.h>
#import <sys/un.h>
#import <stdio.h>
#import <stdlib.h>
#import <string.h>
#import <unistd.h>

static void Finish(int signal) {
    _exit(0);
}

int main(int argc, char **argv) {
    int syslogd = socket(AF_UNIX, SOCK_STREAM, 0);
    struct sockaddr_un address = {.sun_family = AF_UNIX};
    strcpy(address.sun_path, "/var/run/lockdown/syslog.sock");
    if (connect(syslogd, (void *)&address, sizeof address)) {
        perror("syslog.sock");
        return 1;
    }
    write(syslogd, "*\n", 2); // select all log lines
    sleep(1);
    signal(SIGALRM, Finish);
    alarm(argc > 1 ? atoi(argv[1]) : 10);
    write(syslogd, "watch\n", 6); // send new lines as they come
    char buffer[8192];
    ssize_t length;
    while ((length = read(syslogd, buffer, sizeof buffer)) > 0)
        write(STDOUT_FILENO, buffer, length);
    return 0;
}
