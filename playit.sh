#!/bin/bash

# Ensure the script is running from the directory where the binaries are located,
# or absolute paths are used.

echo "Starting Playit Service in the background..."
# Run the background process with sudo
sudo ./mc/playit-linux-amd64 > playit-daemon.log 2>&1 &

# Capture the PID of the background process
BACKGROUND_PID=$!

# Function to clean up the background process when you exit the script
cleanup() {
    echo ""
    echo "Shutting down background playit services (PID: $BACKGROUND_PID)..."
    sudo kill $BACKGROUND_PID
    exit 0
}

# Trap Ctrl+C (SIGINT) and exit signals to trigger the cleanup function
trap cleanup SIGINT SIGTERM

# Give the background daemon a brief moment to initialize
sleep 2

echo "Launching Playit Ips..."
echo "----------------------------------------------------"
# Run the foreground process
./mc/playit-cli-linux-amd64

# If the foreground process exits normally, still run cleanup
cleanup