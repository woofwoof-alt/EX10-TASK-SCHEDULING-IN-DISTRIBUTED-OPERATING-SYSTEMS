#include "../include/common.h"

// Kiểm tra số nguyên tố
int is_prime(int n) {
    if (n < 2) return 0;
    if (n == 2) return 1;
    if (n % 2 == 0) return 0;
    for (int i = 3; i <= sqrt(n); i += 2) {
        if (n % i == 0) return 0;
    }
    return 1;
}

// Task 1: Đếm số nguyên tố
int prime_count(int n) {
    int count = 0;
    for (int i = 2; i <= n; i++) {
        if (is_prime(i)) count++;
    }
    return count;
}

// Task 2: Nhân ma trận 200x200
void matrix_multiply(double result[200][200]) {
    double A[200][200], B[200][200];
    
    // Khởi tạo ma trận ngẫu nhiên
    srand(time(NULL));
    for (int i = 0; i < 200; i++) {
        for (int j = 0; j < 200; j++) {
            A[i][j] = (double)rand() / RAND_MAX;
            B[i][j] = (double)rand() / RAND_MAX;
            result[i][j] = 0;
        }
    }
    
    // Nhân ma trận
    for (int i = 0; i < 200; i++) {
        for (int k = 0; k < 200; k++) {
            for (int j = 0; j < 200; j++) {
                result[i][j] += A[i][k] * B[k][j];
            }
        }
    }
}

// Task 3: Monte Carlo tính Pi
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

// Task 4: Đếm từ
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

// Execute task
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
            
        default:
            printf("[Worker] Unknown task type: %d\n", msg->operation);
    }
    
    msg->type = MSG_RESULT;
}
