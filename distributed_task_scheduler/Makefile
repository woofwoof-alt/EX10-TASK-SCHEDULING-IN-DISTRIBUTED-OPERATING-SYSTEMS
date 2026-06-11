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
	@echo "✓ Master compiled successfully"

worker: $(WORKER_OBJ)
	$(CC) $(CFLAGS) -o $@ $^ $(LDFLAGS)
	@echo "✓ Worker compiled successfully"

$(BUILD_DIR)/%.o: $(SRC_DIR)/%.c
	$(CC) $(CFLAGS) -c $< -o $@

clean:
	rm -f $(TARGETS) $(BUILD_DIR)/*.o
	rmdir $(BUILD_DIR) 2>/dev/null || true
	@echo "✓ Cleaned all files"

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
	@echo "Starting all workers..."
	@./worker 1 4 &
	@./worker 2 4 &
	@./worker 3 4 &
	@echo "All workers started"

stop:
	@killall master worker 2>/dev/null || true
	@echo "Stopped all processes"

help:
	@echo "========================================="
	@echo "Distributed Task Scheduler - Commands"
	@echo "========================================="
	@echo "Build:"
	@echo "  make          - Build project"
	@echo "  make clean    - Clean build files"
	@echo "  make rebuild  - Clean and rebuild"
	@echo ""
	@echo "Run (in separate terminals):"
	@echo "  make run-master      - Run master node"
	@echo "  make run-worker1     - Run worker 1"
	@echo "  make run-worker2     - Run worker 2"
	@echo "  make run-worker3     - Run worker 3"
	@echo "  make run-all-workers - Run all workers in background"
	@echo ""
	@echo "Other:"
	@echo "  make stop       - Stop all processes"
	@echo "  make help       - Show this help"

.PHONY: all clean rebuild run-master run-worker1 run-worker2 run-worker3 run-all-workers stop help
