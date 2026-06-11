#!/bin/bash

echo "====================================="
echo "Failure Recovery Test"
echo "====================================="

# Start master
echo "Starting Master..."
./master fifo &
MASTER_PID=$!
sleep 2

# Start 3 workers
echo "Starting 3 workers..."
./worker 1 4 &
W1_PID=$!
./worker 2 4 &
W2_PID=$!
./worker 3 4 &
W3_PID=$!

sleep 3

echo ""
echo "All workers running. Killing Worker 2 in 5 seconds..."
sleep 5

# Kill worker 2
echo "💀 Killing Worker 2 (PID: $W2_PID) 💀"
kill -9 $W2_PID

echo ""
echo "Observing task reassignment..."
echo "Master should reassign tasks from failed worker"
echo ""

sleep 10

echo ""
echo "Stopping remaining processes..."
kill $W1_PID $W3_PID $MASTER_PID 2>/dev/null
killall master worker 2>/dev/null

echo "Test completed - Check master output above for task reassignment"
