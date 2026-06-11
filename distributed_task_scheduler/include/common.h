#ifndef COMMON_H
#define COMMON_H

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <pthread.h>
#include <signal.h>
#include <errno.h>
#include <time.h>
#include <stdbool.h>
#include <arpa/inet.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <math.h>

// Network configuration
#define MASTER_PORT 5555
#define MASTER_HOST "127.0.0.1"
#define BUFFER_SIZE 65536
#define MAX_WORKERS 32
#define MAX_TASKS 1000
#define MAX_QUEUE_SIZE 1000

// Heartbeat configuration
#define HEARTBEAT_INTERVAL 2
#define HEARTBEAT_TIMEOUT 6

// Task status
#define TASK_STATUS_READY     0
#define TASK_STATUS_RUNNING   1
#define TASK_STATUS_COMPLETED 2
#define TASK_STATUS_FAILED    3

// Worker status
#define WORKER_ALIVE   1
#define WORKER_DEAD    0

// Scheduling policies (đổi tên để tránh conflict với SCHED_FIFO của hệ thống)
#define SCHED_POLICY_FIFO        0
#define SCHED_POLICY_ROUND_ROBIN 1
#define SCHED_POLICY_LEAST_LOADED 2

// Message types
#define MSG_REGISTER    1
#define MSG_HEARTBEAT   2
#define MSG_TASK        3
#define MSG_RESULT      4
#define MSG_TASK_COMPLETE 5

// Task types
#define TASK_PRIME_COUNT    1
#define TASK_MATRIX_MULT    2
#define TASK_MONTE_CARLO_PI 3
#define TASK_WORD_COUNT     4

typedef struct {
    int worker_id;
    int status;
    int current_load;
    time_t last_heartbeat;
    int socket_fd;
    char ip[16];
} WorkerInfo;

typedef struct {
    int task_id;
    int status;
    int operation;
    int input_int;
    int assigned_worker;
    double result_double;
    int result_int;
    time_t submit_time;
    time_t start_time;
    time_t complete_time;
} Task;

typedef struct {
    int type;
    int worker_id;
    int task_id;
    int operation;
    int input_int;
    double result_double;
    int result_int;
    int cpu_cores;
    int current_load;
    char data[1024];
} Message;

typedef struct {
    WorkerInfo workers[MAX_WORKERS];
    Task tasks[MAX_TASKS];
    int task_queue[MAX_QUEUE_SIZE];
    int task_queue_front;
    int task_queue_rear;
    int task_queue_count;
    int next_task_id;
    int scheduler_policy;
    int rr_next_worker;
    pthread_mutex_t master_mutex;
    volatile int running;
} MasterContext;

// Function prototypes
void error_exit(const char *msg);
long long get_current_time_ms();
void sleep_ms(int ms);
int send_message(int sock_fd, Message *msg);
int receive_message(int sock_fd, Message *msg);
void create_message(Message *msg, int type, int worker_id, int task_id);

#endif
