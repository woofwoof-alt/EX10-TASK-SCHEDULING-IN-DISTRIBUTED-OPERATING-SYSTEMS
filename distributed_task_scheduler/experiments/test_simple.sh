#!/bin/bash

echo "====================================="
echo "Distributed Task Scheduler - Simple Test"
echo "====================================="

# Start master
echo "Starting Master..."
./master fifo &
MASTER_PID=$!
sleep 2

# Start workers
echo "Starting Workers..."
./worker 1 4 &
W1_PID=$!
./worker 2 4 &
W2_PID=$!
./worker 3 4 &
W3_PID=$!

echo ""
echo "All components started. Running for 15 seconds..."
echo "Watch the output for task execution"
echo ""

sleep 15

echo ""
echo "Stopping all processes..."
kill $MASTER_PID $W1_PID $W2_PID $W3_PID 2>/dev/null
killall master worker 2>/dev/null

echo "Test completed!"
