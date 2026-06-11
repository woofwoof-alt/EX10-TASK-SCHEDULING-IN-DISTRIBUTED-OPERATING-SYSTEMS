#include "../include/common.h"
#include <sys/select.h>

MasterContext master;

void init_master() {
    memset(&master, 0, sizeof(MasterContext));
    master.task_queue_front = 0;
    master.task_queue_rear = 0;
    master.task_queue_count = 0;
    master.next_task_id = 1;
    master.scheduler_policy = SCHED_POLICY_FIFO;
    master.rr_next_worker = 0;
    master.running = 1;
    pthread_mutex_init(&master.master_mutex, NULL);
    
    for (int i = 0; i < MAX_WORKERS; i++) {
        master.workers[i].worker_id = -1;
        master.workers[i].status = WORKER_DEAD;
        master.workers[i].current_load = 0;
    }
}

int find_worker_by_id(int worker_id) {
    for (int i = 0; i < MAX_WORKERS; i++) {
        if (master.workers[i].worker_id == worker_id && 
            master.workers[i].status == WORKER_ALIVE) {
            return i;
        }
    }
    return -1;
}

int find_free_worker_slot() {
    for (int i = 0; i < MAX_WORKERS; i++) {
        if (master.workers[i].worker_id == -1) {
            return i;
        }
    }
    return -1;
}

int get_alive_worker_count() {
    int count = 0;
    for (int i = 0; i < MAX_WORKERS; i++) {
        if (master.workers[i].status == WORKER_ALIVE) {
            count++;
        }
    }
    return count;
}

void add_task_to_queue(int task_id) {
    pthread_mutex_lock(&master.master_mutex);
    if (master.task_queue_count < MAX_QUEUE_SIZE) {
        master.task_queue[master.task_queue_rear] = task_id;
        master.task_queue_rear = (master.task_queue_rear + 1) % MAX_QUEUE_SIZE;
        master.task_queue_count++;
        printf("[Master] Task %d added to queue (size: %d)\n", 
               task_id, master.task_queue_count);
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
    int alive_workers[MAX_WORKERS];
    int alive_count = 0;
    
    for (int i = 0; i < MAX_WORKERS; i++) {
        if (master.workers[i].status == WORKER_ALIVE) {
            alive_workers[alive_count++] = i;
        }
    }
    
    if (alive_count == 0) {
        pthread_mutex_unlock(&master.master_mutex);
        return -1;
    }
    
    switch (master.scheduler_policy) {
        case SCHED_POLICY_FIFO:
            selected = alive_workers[0];
            break;
            
        case SCHED_POLICY_ROUND_ROBIN:
            selected = alive_workers[master.rr_next_worker % alive_count];
            master.rr_next_worker++;
            break;
            
        case SCHED_POLICY_LEAST_LOADED:
            selected = alive_workers[0];
            for (int i = 1; i < alive_count; i++) {
                if (master.workers[alive_workers[i]].current_load < 
                    master.workers[selected].current_load) {
                    selected = alive_workers[i];
                }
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
        printf("[Master] No available workers for task %d, will retry later\n", task_id);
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
    
    printf("[Master] Scheduled task %d to worker %d (load: %d)\n", 
           task_id, worker_id, worker->current_load);
    
    pthread_mutex_unlock(&master.master_mutex);
}

void* scheduler_thread(void* arg) {
    (void)arg;
    while (master.running) {
        // Only schedule if there are alive workers
        if (get_alive_worker_count() > 0) {
            int task_id = get_next_task();
            if (task_id != -1) {
                schedule_task(task_id);
            }
        }
        sleep_ms(100);
    }
    return NULL;
}

void* heartbeat_monitor(void* arg) {
    (void)arg;
    while (master.running) {
        time_t now = time(NULL);
        
        pthread_mutex_lock(&master.master_mutex);
        
        for (int i = 0; i < MAX_WORKERS; i++) {
            if (master.workers[i].status == WORKER_ALIVE) {
                if (now - master.workers[i].last_heartbeat > HEARTBEAT_TIMEOUT) {
                    printf("[Master] Worker %d failed (no heartbeat for %ld seconds)\n",
                           master.workers[i].worker_id, 
                           now - master.workers[i].last_heartbeat);
                    
                    master.workers[i].status = WORKER_DEAD;
                    
                    // Reassign tasks
                    for (int t = 0; t < MAX_TASKS; t++) {
                        if (master.tasks[t].assigned_worker == master.workers[i].worker_id &&
                            master.tasks[t].status == TASK_STATUS_RUNNING) {
                            master.tasks[t].status = TASK_STATUS_READY;
                            master.tasks[t].assigned_worker = -1;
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
            printf("[Master] Worker %d registered (cpu_cores: %d)\n", 
                   msg->worker_id, msg->cpu_cores);
            master.workers[worker_idx].status = WORKER_ALIVE;
            master.workers[worker_idx].last_heartbeat = time(NULL);
            master.workers[worker_idx].current_load = 0;
            master.workers[worker_idx].worker_id = msg->worker_id;
            break;
            
        case MSG_HEARTBEAT:
            master.workers[worker_idx].last_heartbeat = time(NULL);
            master.workers[worker_idx].current_load = msg->current_load;
            break;
            
        case MSG_RESULT:
            printf("[Master] Received result from worker %d for task %d\n",
                   msg->worker_id, msg->task_id);
            
            if (msg->task_id < MAX_TASKS) {
                master.tasks[msg->task_id].status = TASK_STATUS_COMPLETED;
                master.tasks[msg->task_id].complete_time = time(NULL);
                master.workers[worker_idx].current_load--;
            }
            break;
    }
}

void run_master() {
    int server_fd, client_fd;
    struct sockaddr_in address;
    int opt = 1;
    int addrlen = sizeof(address);
    
    if ((server_fd = socket(AF_INET, SOCK_STREAM, 0)) == 0) {
        error_exit("socket failed");
    }
    
    if (setsockopt(server_fd, SOL_SOCKET, SO_REUSEADDR, &opt, sizeof(opt))) {
        error_exit("setsockopt");
    }
    
    address.sin_family = AF_INET;
    address.sin_addr.s_addr = INADDR_ANY;
    address.sin_port = htons(MASTER_PORT);
    
    if (bind(server_fd, (struct sockaddr *)&address, sizeof(address)) < 0) {
        error_exit("bind failed");
    }
    
    if (listen(server_fd, 10) < 0) {
        error_exit("listen");
    }
    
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
                if (master.workers[i].socket_fd > max_fd) {
                    max_fd = master.workers[i].socket_fd;
                }
            }
        }
        pthread_mutex_unlock(&master.master_mutex);
        
        select(max_fd + 1, &readfds, NULL, NULL, NULL);
        
        if (FD_ISSET(server_fd, &readfds)) {
            if ((client_fd = accept(server_fd, (struct sockaddr *)&address, 
                                    (socklen_t*)&addrlen)) >= 0) {
                Message msg;
                if (receive_message(client_fd, &msg) && msg.type == MSG_REGISTER) {
                    int slot = find_free_worker_slot();
                    if (slot != -1) {
                        master.workers[slot].worker_id = msg.worker_id;
                        master.workers[slot].socket_fd = client_fd;
                        master.workers[slot].status = WORKER_ALIVE;
                        master.workers[slot].last_heartbeat = time(NULL);
                        strcpy(master.workers[slot].ip, inet_ntoa(address.sin_addr));
                        printf("[Master] Worker %d connected from %s\n", 
                               msg.worker_id, master.workers[slot].ip);
                    }
                }
            }
        }
        
        pthread_mutex_lock(&master.master_mutex);
        for (int i = 0; i < MAX_WORKERS; i++) {
            if (master.workers[i].status == WORKER_ALIVE && 
                FD_ISSET(master.workers[i].socket_fd, &readfds)) {
                Message msg;
                if (receive_message(master.workers[i].socket_fd, &msg)) {
                    handle_message(&msg, i);
                } else {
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
    
    if (task_id >= MAX_TASKS) {
        printf("[Master] Task limit reached!\n");
        return;
    }
    
    master.tasks[task_id].task_id = task_id;
    master.tasks[task_id].status = TASK_STATUS_READY;
    master.tasks[task_id].operation = operation;
    master.tasks[task_id].input_int = input;
    master.tasks[task_id].submit_time = time(NULL);
    master.tasks[task_id].assigned_worker = -1;
    
    add_task_to_queue(task_id);
    printf("[Master] Submitted task %d (type: %d, input: %d)\n", 
           task_id, operation, input);
}

int main(int argc, char *argv[]) {
    init_master();
    
    if (argc > 1) {
        if (strcmp(argv[1], "fifo") == 0) {
            master.scheduler_policy = SCHED_POLICY_FIFO;
            printf("[Master] Using FIFO scheduling\n");
        } else if (strcmp(argv[1], "rr") == 0) {
            master.scheduler_policy = SCHED_POLICY_ROUND_ROBIN;
            printf("[Master] Using Round Robin scheduling\n");
        } else if (strcmp(argv[1], "ll") == 0) {
            master.scheduler_policy = SCHED_POLICY_LEAST_LOADED;
            printf("[Master] Using Least Loaded scheduling\n");
        }
    }
    
    printf("\n[Master] Submitting test tasks...\n");
    submit_task(TASK_PRIME_COUNT, 100000);
    submit_task(TASK_PRIME_COUNT, 200000);
    submit_task(TASK_MONTE_CARLO_PI, 5000000);
    submit_task(TASK_PRIME_COUNT, 50000);
    submit_task(TASK_MATRIX_MULT, 200);
    
    printf("[Master] Waiting for workers to connect...\n");
    
    run_master();
    
    return 0;
}
