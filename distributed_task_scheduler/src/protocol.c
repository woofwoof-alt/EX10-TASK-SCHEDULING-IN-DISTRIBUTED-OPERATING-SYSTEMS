#include "../include/common.h"

void error_exit(const char *msg) {
    perror(msg);
    exit(EXIT_FAILURE);
}

long long get_current_time_ms() {
    struct timeval tv;
    gettimeofday(&tv, NULL);
    return (long long)tv.tv_sec * 1000 + tv.tv_usec / 1000;
}

void sleep_ms(int ms) {
    usleep(ms * 1000);
}

int send_message(int sock_fd, Message *msg) {
    char buffer[BUFFER_SIZE];
    memcpy(buffer, msg, sizeof(Message));
    int sent = send(sock_fd, buffer, sizeof(Message), 0);
    return sent == sizeof(Message);
}

int receive_message(int sock_fd, Message *msg) {
    char buffer[BUFFER_SIZE];
    int received = recv(sock_fd, buffer, sizeof(Message), 0);
    if (received > 0) {
        memcpy(msg, buffer, sizeof(Message));
        return 1;
    }
    return 0;
}

void create_message(Message *msg, int type, int worker_id, int task_id) {
    memset(msg, 0, sizeof(Message));
    msg->type = type;
    msg->worker_id = worker_id;
    msg->task_id = task_id;
}
