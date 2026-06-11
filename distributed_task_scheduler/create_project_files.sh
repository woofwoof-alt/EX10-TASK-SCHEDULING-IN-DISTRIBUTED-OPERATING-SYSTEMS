#!/bin/bash

echo "Creating Distributed Task Scheduler project files..."

# Tạo common.h
cat > include/common.h << 'HEADER_EOF'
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

// Scheduling policies
#define SCHED_FIFO        0
#define SCHED_ROUND_ROBIN 1
#define SCHED_LEAST_LOADED 2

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

void error_exit(const char *msg);
long long get_current_time_ms();
void sleep_ms(int ms);
int send_message(int sock_fd, Message *msg);
int receive_message(int sock_fd, Message *msg);
void create_message(Message *msg, int type, int worker_id, int task_id);

#endif
HEADER_EOF

# Tạo protocol.c
cat > src/protocol.c << 'PROTOCOL_EOF'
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
PROTOCOL_EOF

# Tạo task.c
cat > src/task.c << 'TASK_EOF'
#include "../include/common.h"

int is_prime(int n) {
    if (n < 2) return 0;
    if (n == 2) return 1;
    if (n % 2 == 0) return 0;
    for (int i = 3; i <= sqrt(n); i += 2) {
        if (n % i == 0) return 0;
    }
    return 1;
}

int prime_count(int n) {
    int count = 0;
    for (int i = 2; i <= n; i++) {
        if (is_prime(i)) count++;
    }
    return count;
}

void matrix_multiply(double result[200][200]) {
    double A[200][200], B[200][200];
    srand(time(NULL));
    for (int i = 0; i < 200; i++) {
        for (int j = 0; j < 200; j++) {
            A[i][j] = (double)rand() / RAND_MAX;
            B[i][j] = (double)rand() / RAND_MAX;
            result[i][j] = 0;
        }
    }
    for (int i = 0; i < 200; i++) {
        for (int k = 0; k < 200; k++) {
            for (int j = 0; j < 200; j++) {
                result[i][j] += A[i][k] * B[k][j];
            }
        }
    }
}

double monte_carlo_pi(int samples) {
    int inside = 0;
    srand(time(NULL) ^ (pthread_self() * 12345));
    for (int i = 0; i < samples; i++) {
        double x = (double)rand() / RAND_MAX;
        double y = (double)rand() / RAND_MAX;
        if (x * x + y * y <= 1.0) inside++;
    }
    return 4.0 * inside / samples;
}

int word_count(const char *text) {
    int count = 0, in_word = 0;
    for (int i = 0; text[i] != '\0'; i++) {
        if (text[i] != ' ' && text[i] != '\n' && text[i] != '\t') {
            if (!in_word) {
                count++;
                in_word = 1;
            }
        } else {
            in_word = 0;
        }
    }
    return count;
}

void execute_task(Message *msg) {
    printf("[Worker] Executing task %d (type: %d)\n", msg->task_id, msg->operation);
    switch (msg->operation) {
        case TASK_PRIME_COUNT:
            msg->result_int = prime_count(msg->input_int);
            printf("[Worker] Task %d result: %d primes\n", msg->task_id, msg->result_int);
            break;
        case TASK_MATRIX_MULT: {
            double result[200][200];
            matrix_multiply(result);
            msg->result_double = result[0][0];
            printf("[Worker] Task %d completed matrix multiplication\n", msg->task_id);
            break;
        }
        case TASK_MONTE_CARLO_PI:
            msg->result_double = monte_carlo_pi(msg->input_int);
            printf("[Worker] Task %d result: PI = %f\n", msg->task_id, msg->result_double);
            break;
        case TASK_WORD_COUNT:
            msg->result_int = word_count(msg->data);
            printf("[Worker] Task %d result: %d words\n", msg->task_id, msg->result_int);
            break;
    }
    msg->type = MSG_RESULT;
}
TASK_EOF

# Tạo master.c
cat > src/master.c << 'MASTER_EOF'
#include "../include/common.h"
#include <sys/select.h>

MasterContext master;

void init_master() {
    memset(&master, 0, sizeof(MasterContext));
    master.task_queue_front = 0;
    master.task_queue_rear = 0;
    master.task_queue_count = 0;
    master.next_task_id = 1;
    master.scheduler_policy = SCHED_FIFO;
    master.rr_next_worker = 0;
    master.running = 1;
    pthread_mutex_init(&master.master_mutex, NULL);
    for (int i = 0; i < MAX_WORKERS; i++) {
        master.workers[i].worker_id = -1;
        master.workers[i].status = WORKER_DEAD;
    }
}

int find_worker_by_id(int worker_id) {
    for (int i = 0; i < MAX_WORKERS; i++) {
        if (master.workers[i].worker_id == worker_id && master.workers[i].status == WORKER_ALIVE)
            return i;
    }
    return -1;
}

int find_free_worker_slot() {
    for (int i = 0; i < MAX_WORKERS; i++) {
        if (master.workers[i].worker_id == -1) return i;
    }
    return -1;
}

void add_task_to_queue(int task_id) {
    pthread_mutex_lock(&master.master_mutex);
    if (master.task_queue_count < MAX_QUEUE_SIZE) {
        master.task_queue[master.task_queue_rear] = task_id;
        master.task_queue_rear = (master.task_queue_rear + 1) % MAX_QUEUE_SIZE;
        master.task_queue_count++;
        printf("[Master] Task %d added to queue (size: %d)\n", task_id, master.task_queue_count);
    }
    pthread_mutex_unlock(&master.master_mutex);
}

int get_next_task() {
    pthread_mutex_lock(&master.master_mutex);
    int task_id = -1;
    if (master.task_queue_count > 0) {
        task_id = master.task_queue[master.task_queue_front];
        master.task_queue_front = (master.task_queue_front + 1) % MAX_QUEUE_SIZE;
        master.task_queue_count--;
    }
    pthread_mutex_unlock(&master.master_mutex);
    return task_id;
}

int select_worker() {
    pthread_mutex_lock(&master.master_mutex);
    int selected = -1;
    int alive_workers[MAX_WORKERS], alive_count = 0;
    for (int i = 0; i < MAX_WORKERS; i++) {
        if (master.workers[i].status == WORKER_ALIVE)
            alive_workers[alive_count++] = i;
    }
    if (alive_count == 0) {
        pthread_mutex_unlock(&master.master_mutex);
        return -1;
    }
    switch (master.scheduler_policy) {
        case SCHED_FIFO:
            selected = alive_workers[0];
            break;
        case SCHED_ROUND_ROBIN:
            selected = alive_workers[master.rr_next_worker % alive_count];
            master.rr_next_worker++;
            break;
        case SCHED_LEAST_LOADED:
            selected = alive_workers[0];
            for (int i = 1; i < alive_count; i++) {
                if (master.workers[alive_workers[i]].current_load < master.workers[selected].current_load)
                    selected = alive_workers[i];
            }
            break;
    }
    int worker_id = master.workers[selected].worker_id;
    pthread_mutex_unlock(&master.master_mutex);
    return worker_id;
}

void schedule_task(int task_id) {
    int worker_id = select_worker();
    if (worker_id == -1) {
        printf("[Master] No available workers for task %d\n", task_id);
        return;
    }
    int worker_idx = find_worker_by_id(worker_id);
    if (worker_idx == -1) return;
    pthread_mutex_lock(&master.master_mutex);
    Task *task = &master.tasks[task_id];
    WorkerInfo *worker = &master.workers[worker_idx];
    task->status = TASK_STATUS_RUNNING;
    task->assigned_worker = worker_id;
    task->start_time = time(NULL);
    worker->current_load++;
    Message msg;
    create_message(&msg, MSG_TASK, worker_id, task_id);
    msg.operation = task->operation;
    msg.input_int = task->input_int;
    send_message(worker->socket_fd, &msg);
    printf("[Master] Scheduled task %d to worker %d (load: %d)\n", task_id, worker_id, worker->current_load);
    pthread_mutex_unlock(&master.master_mutex);
}

void* scheduler_thread(void* arg) {
    while (master.running) {
        int task_id = get_next_task();
        if (task_id != -1) schedule_task(task_id);
        sleep_ms(100);
    }
    return NULL;
}

void* heartbeat_monitor(void* arg) {
    while (master.running) {
        time_t now = time(NULL);
        pthread_mutex_lock(&master.master_mutex);
        for (int i = 0; i < MAX_WORKERS; i++) {
            if (master.workers[i].status == WORKER_ALIVE) {
                if (now - master.workers[i].last_heartbeat > HEARTBEAT_TIMEOUT) {
                    printf("[Master] Worker %d failed\n", master.workers[i].worker_id);
                    master.workers[i].status = WORKER_DEAD;
                    for (int t = 0; t < MAX_TASKS; t++) {
                        if (master.tasks[t].assigned_worker == master.workers[i].worker_id &&
                            master.tasks[t].status == TASK_STATUS_RUNNING) {
                            master.tasks[t].status = TASK_STATUS_READY;
                            add_task_to_queue(t);
                            printf("[Master] Reassigned task %d\n", t);
                        }
                    }
                    close(master.workers[i].socket_fd);
                }
            }
        }
        pthread_mutex_unlock(&master.master_mutex);
        sleep(1);
    }
    return NULL;
}

void handle_message(Message *msg, int worker_idx) {
    switch (msg->type) {
        case MSG_REGISTER:
            printf("[Master] Worker %d registered\n", msg->worker_id);
            master.workers[worker_idx].status = WORKER_ALIVE;
            master.workers[worker_idx].last_heartbeat = time(NULL);
            master.workers[worker_idx].current_load = 0;
            break;
        case MSG_HEARTBEAT:
            master.workers[worker_idx].last_heartbeat = time(NULL);
            master.workers[worker_idx].current_load = msg->current_load;
            break;
        case MSG_RESULT:
            printf("[Master] Result from worker %d for task %d\n", msg->worker_id, msg->task_id);
            if (msg->task_id < MAX_TASKS) {
                master.tasks[msg->task_id].status = TASK_STATUS_COMPLETED;
                master.workers[worker_idx].current_load--;
            }
            break;
    }
}

void run_master() {
    int server_fd, client_fd;
    struct sockaddr_in address;
    int opt = 1, addrlen = sizeof(address);
    if ((server_fd = socket(AF_INET, SOCK_STREAM, 0)) == 0) error_exit("socket failed");
    if (setsockopt(server_fd, SOL_SOCKET, SO_REUSEADDR, &opt, sizeof(opt))) error_exit("setsockopt");
    address.sin_family = AF_INET;
    address.sin_addr.s_addr = INADDR_ANY;
    address.sin_port = htons(MASTER_PORT);
    if (bind(server_fd, (struct sockaddr *)&address, sizeof(address)) < 0) error_exit("bind failed");
    if (listen(server_fd, 10) < 0) error_exit("listen");
    printf("[Master] Listening on port %d\n", MASTER_PORT);
    pthread_t sched_thread, monitor_thread;
    pthread_create(&sched_thread, NULL, scheduler_thread, NULL);
    pthread_create(&monitor_thread, NULL, heartbeat_monitor, NULL);
    fd_set readfds;
    while (master.running) {
        FD_ZERO(&readfds);
        FD_SET(server_fd, &readfds);
        int max_fd = server_fd;
        pthread_mutex_lock(&master.master_mutex);
        for (int i = 0; i < MAX_WORKERS; i++) {
            if (master.workers[i].status == WORKER_ALIVE) {
                FD_SET(master.workers[i].socket_fd, &readfds);
                if (master.workers[i].socket_fd > max_fd) max_fd = master.workers[i].socket_fd;
            }
        }
        pthread_mutex_unlock(&master.master_mutex);
        select(max_fd + 1, &readfds, NULL, NULL, NULL);
        if (FD_ISSET(server_fd, &readfds)) {
            if ((client_fd = accept(server_fd, (struct sockaddr *)&address, (socklen_t*)&addrlen)) >= 0) {
                Message msg;
                if (receive_message(client_fd, &msg) && msg.type == MSG_REGISTER) {
                    int slot = find_free_worker_slot();
                    if (slot != -1) {
                        master.workers[slot].worker_id = msg.worker_id;
                        master.workers[slot].socket_fd = client_fd;
                        master.workers[slot].status = WORKER_ALIVE;
                        master.workers[slot].last_heartbeat = time(NULL);
                        printf("[Master] Worker %d connected\n", msg.worker_id);
                    }
                }
            }
        }
        pthread_mutex_lock(&master.master_mutex);
        for (int i = 0; i < MAX_WORKERS; i++) {
            if (master.workers[i].status == WORKER_ALIVE && FD_ISSET(master.workers[i].socket_fd, &readfds)) {
                Message msg;
                if (receive_message(master.workers[i].socket_fd, &msg))
                    handle_message(&msg, i);
                else {
                    master.workers[i].status = WORKER_DEAD;
                    close(master.workers[i].socket_fd);
                }
            }
        }
        pthread_mutex_unlock(&master.master_mutex);
    }
    close(server_fd);
}

void submit_task(int operation, int input) {
    int task_id = master.next_task_id++;
    if (task_id >= MAX_TASKS) return;
    master.tasks[task_id].task_id = task_id;
    master.tasks[task_id].status = TASK_STATUS_READY;
    master.tasks[task_id].operation = operation;
    master.tasks[task_id].input_int = input;
    master.tasks[task_id].submit_time = time(NULL);
    add_task_to_queue(task_id);
    printf("[Master] Submitted task %d (type: %d)\n", task_id, operation);
}

int main(int argc, char *argv[]) {
    init_master();
    if (argc > 1) {
        if (strcmp(argv[1], "fifo") == 0) master.scheduler_policy = SCHED_FIFO;
        else if (strcmp(argv[1], "rr") == 0) master.scheduler_policy = SCHED_ROUND_ROBIN;
        else if (strcmp(argv[1], "ll") == 0) master.scheduler_policy = SCHED_LEAST_LOADED;
    }
    submit_task(TASK_PRIME_COUNT, 100000);
    submit_task(TASK_PRIME_COUNT, 200000);
    submit_task(TASK_MONTE_CARLO_PI, 5000000);
    submit_task(TASK_PRIME_COUNT, 50000);
    submit_task(TASK_MATRIX_MULT, 200);
    run_master();
    return 0;
}
MASTER_EOF

# Tạo worker.c
cat > src/worker.c << 'WORKER_EOF'
#include "../include/common.h"
#include "../src/task.c"

typedef struct {
    int worker_id;
    int socket_fd;
    volatile int running;
    int cpu_cores;
} WorkerContext;

WorkerContext worker;

void* heartbeat_sender(void* arg) {
    while (worker.running) {
        Message msg;
        create_message(&msg, MSG_HEARTBEAT, worker.worker_id, 0);
        send_message(worker.socket_fd, &msg);
        sleep(HEARTBEAT_INTERVAL);
    }
    return NULL;
}

void* task_receiver(void* arg) {
    while (worker.running) {
        Message msg;
        if (receive_message(worker.socket_fd, &msg)) {
            if (msg.type == MSG_TASK) {
                printf("[Worker %d] Received task %d\n", worker.worker_id, msg.task_id);
                execute_task(&msg);
                send_message(worker.socket_fd, &msg);
            }
        } else break;
    }
    return NULL;
}

int register_with_master(int sock_fd, int worker_id, int cpu_cores) {
    Message msg;
    create_message(&msg, MSG_REGISTER, worker_id, 0);
    msg.cpu_cores = cpu_cores;
    return send_message(sock_fd, &msg);
}

int connect_to_master() {
    int sock_fd;
    struct sockaddr_in serv_addr;
    if ((sock_fd = socket(AF_INET, SOCK_STREAM, 0)) < 0) error_exit("socket failed");
    serv_addr.sin_family = AF_INET;
    serv_addr.sin_port = htons(MASTER_PORT);
    if (inet_pton(AF_INET, MASTER_HOST, &serv_addr.sin_addr) <= 0) error_exit("invalid address");
    if (connect(sock_fd, (struct sockaddr *)&serv_addr, sizeof(serv_addr)) < 0) error_exit("connection failed");
    return sock_fd;
}

int main(int argc, char *argv[]) {
    worker.worker_id = (argc > 1) ? atoi(argv[1]) : 1;
    worker.cpu_cores = (argc > 2) ? atoi(argv[2]) : 4;
    worker.running = 1;
    printf("[Worker %d] Starting...\n", worker.worker_id);
    worker.socket_fd = connect_to_master();
    if (!register_with_master(worker.socket_fd, worker.worker_id, worker.cpu_cores))
        error_exit("registration failed");
    pthread_t heartbeat_thread, receiver_thread;
    pthread_create(&heartbeat_thread, NULL, heartbeat_sender, NULL);
    pthread_create(&receiver_thread, NULL, task_receiver, NULL);
    pthread_join(receiver_thread, NULL);
    pthread_join(heartbeat_thread, NULL);
    close(worker.socket_fd);
    return 0;
}
WORKER_EOF

# Tạo Makefile
cat > Makefile << 'MAKEFILE_EOF'
CC = gcc
CFLAGS = -Wall -Wextra -pthread -O2 -g -Iinclude
LDFLAGS = -pthread -lm

TARGETS = master worker
SRC_DIR = src
BUILD_DIR = build

MASTER_SRC = $(SRC_DIR)/master.c $(SRC_DIR)/protocol.c
WORKER_SRC = $(SRC_DIR)/worker.c $(SRC_DIR)/protocol.c
MASTER_OBJ = $(BUILD_DIR)/master.o $(BUILD_DIR)/protocol.o
WORKER_OBJ = $(BUILD_DIR)/worker.o $(BUILD_DIR)/protocol.o

all: $(BUILD_DIR) $(TARGETS)

$(BUILD_DIR):
	mkdir -p $(BUILD_DIR)

master: $(MASTER_OBJ)
	$(CC) $(CFLAGS) -o $@ $^ $(LDFLAGS)
	@echo "✓ Master compiled"

worker: $(WORKER_OBJ)
	$(CC) $(CFLAGS) -o $@ $^ $(LDFLAGS)
	@echo "✓ Worker compiled"

$(BUILD_DIR)/%.o: $(SRC_DIR)/%.c
	$(CC) $(CFLAGS) -c $< -o $@

clean:
	rm -f $(TARGETS) $(BUILD_DIR)/*.o
	rmdir $(BUILD_DIR) 2>/dev/null || true
	@echo "✓ Cleaned"

rebuild: clean all

run-master: master
	./master fifo

run-worker1: worker
	./worker 1 4

run-worker2: worker
	./worker 2 4

run-worker3: worker
	./worker 3 4

run-all-workers: worker
	./worker 1 4 & ./worker 2 4 & ./worker 3 4 &
	@echo "All workers started"

stop:
	killall master worker 2>/dev/null || true

help:
	@echo "Available commands:"
	@echo "  make            - Build project"
	@echo "  make clean      - Clean build files"
	@echo "  make rebuild    - Clean and rebuild"
	@echo "  make run-master - Run master node"
	@echo "  make run-worker1-3 - Run workers"
	@echo "  make run-all-workers - Run all workers"
	@echo "  make stop       - Stop all processes"

.PHONY: all clean rebuild run-master run-worker1 run-worker2 run-worker3 run-all-workers stop help
MAKEFILE_EOF

# Tạo experiment scripts
cat > experiments/test_simple.sh << 'EXP_EOF'
#!/bin/bash
echo "=== Simple Test ==="
./master fifo &
MASTER_PID=$!
sleep 2
./worker 1 4 &
./worker 2 4 &
sleep 15
killall master worker 2>/dev/null
echo "Test completed"
EXP_EOF

chmod +x experiments/test_simple.sh

echo "✅ All files created successfully!"
echo "📁 Project location: $(pwd)"
echo ""
echo "Next steps:"
echo "  cd $(pwd)"
echo "  make"
echo "  ./master fifo &  # In one terminal"
echo "  ./worker 1 4     # In another terminal"
