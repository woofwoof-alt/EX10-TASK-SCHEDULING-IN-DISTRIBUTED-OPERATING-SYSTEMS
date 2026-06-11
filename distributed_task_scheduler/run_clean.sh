#!/bin/bash

echo "========================================="
echo "Cleaning up old processes..."
echo "========================================="

# Kill all existing processes
killall master worker 2>/dev/null
pkill -9 master 2>/dev/null
pkill -9 worker 2>/dev/null

# Wait for ports to be released
sleep 2

echo ""
echo "========================================="
echo "Starting Distributed Task Scheduler"
echo "========================================="

# Start master in background
echo "Starting Master..."
./master fifo > master.log 2>&1 &
MASTER_PID=$!
echo "Master PID: $MASTER_PID"

# Wait for master to initialize
sleep 2

# Check if master is running
if ! kill -0 $MASTER_PID 2>/dev/null; then
    echo "ERROR: Master failed to start!"
    cat master.log
    exit 1
fi

# Start workers
echo "Starting Workers..."
./worker 1 4 > worker1.log 2>&1 &
W1_PID=$!
./worker 2 4 > worker2.log 2>&1 &
W2_PID=$!
./worker 3 4 > worker3.log 2>&1 &
W3_PID=$!

echo "Worker 1 PID: $W1_PID"
echo "Worker 2 PID: $W2_PID"
echo "Worker 3 PID: $W3_PID"

echo ""
echo "========================================="
echo "All components started!"
echo "========================================="
echo ""
echo "View logs:"
echo "  Master log:   tail -f master.log"
echo "  Worker 1 log: tail -f worker1.log"
echo "  Worker 2 log: tail -f worker2.log"
echo "  Worker 3 log: tail -f worker3.log"
echo ""
echo "Press Ctrl+C to stop all processes"
echo ""

# Function to cleanup on exit
cleanup() {
    echo ""
    echo "Stopping all processes..."
    kill $MASTER_PID $W1_PID $W2_PID $W3_PID 2>/dev/null
    killall master worker 2>/dev/null
    echo "Done!"
    exit 0
}

# Trap Ctrl+C
trap cleanup INT

# Keep script running and show master log
tail -f master.log
