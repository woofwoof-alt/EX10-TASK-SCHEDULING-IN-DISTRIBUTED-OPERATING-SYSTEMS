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
    (void)arg; // Suppress unused parameter warning
    while (worker.running) {
        Message msg;
        create_message(&msg, MSG_HEARTBEAT, worker.worker_id, 0);
        msg.current_load = 0;
        
        if (send_message(worker.socket_fd, &msg)) {
            // Heartbeat sent successfully
        } else {
            printf("[Worker %d] Failed to send heartbeat\n", worker.worker_id);
        }
        
        sleep(HEARTBEAT_INTERVAL);
    }
    return NULL;
}

void* task_receiver(void* arg) {
    (void)arg; // Suppress unused parameter warning
    while (worker.running) {
        Message msg;
        if (receive_message(worker.socket_fd, &msg)) {
            if (msg.type == MSG_TASK) {
                printf("[Worker %d] Received task %d (type: %d)\n", 
                       worker.worker_id, msg.task_id, msg.operation);
                
                execute_task(&msg);
                
                if (send_message(worker.socket_fd, &msg)) {
                    printf("[Worker %d] Task %d completed and result sent\n", 
                           worker.worker_id, msg.task_id);
                }
            }
        } else {
            if (worker.running) {
                printf("[Worker %d] Connection to master lost\n", worker.worker_id);
                break;
            }
        }
    }
    return NULL;
}

int register_with_master(int sock_fd, int worker_id, int cpu_cores) {
    Message msg;
    create_message(&msg, MSG_REGISTER, worker_id, 0);
    msg.cpu_cores = cpu_cores;
    
    if (!send_message(sock_fd, &msg)) {
        return 0;
    }
    
    printf("[Worker %d] Registered with master (CPU cores: %d)\n", 
           worker_id, cpu_cores);
    return 1;
}

int connect_to_master() {
    int sock_fd;
    struct sockaddr_in serv_addr;
    
    if ((sock_fd = socket(AF_INET, SOCK_STREAM, 0)) < 0) {
        error_exit("socket failed");
    }
    
    serv_addr.sin_family = AF_INET;
    serv_addr.sin_port = htons(MASTER_PORT);
    
    if (inet_pton(AF_INET, MASTER_HOST, &serv_addr.sin_addr) <= 0) {
        error_exit("invalid address");
    }
    
    if (connect(sock_fd, (struct sockaddr *)&serv_addr, sizeof(serv_addr)) < 0) {
        error_exit("connection failed");
    }
    
    return sock_fd;
}

int main(int argc, char *argv[]) {
    worker.worker_id = (argc > 1) ? atoi(argv[1]) : 1;
    worker.cpu_cores = (argc > 2) ? atoi(argv[2]) : 4;
    worker.running = 1;
    
    printf("[Worker %d] Starting...\n", worker.worker_id);
    
    worker.socket_fd = connect_to_master();
    
    if (!register_with_master(worker.socket_fd, worker.worker_id, worker.cpu_cores)) {
        error_exit("registration failed");
    }
    
    pthread_t heartbeat_thread, receiver_thread;
    pthread_create(&heartbeat_thread, NULL, heartbeat_sender, NULL);
    pthread_create(&receiver_thread, NULL, task_receiver, NULL);
    
    pthread_join(receiver_thread, NULL);
    pthread_join(heartbeat_thread, NULL);
    
    close(worker.socket_fd);
    printf("[Worker %d] Shutting down\n", worker.worker_id);
    
    return 0;
}
