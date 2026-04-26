#!/bin/bash
# XGestures launcher
# This script activates the virtual environment and starts the daemon.

SCRIPT_DIR="$HOME/xgestures"
LOGFILE="$SCRIPT_DIR/xgestures.log"

echo "[$(date)] Starting XGestures..." >> "$LOGFILE"

# Wait for display to be ready (important on login)
sleep 3

# Activate venv and run
source "$SCRIPT_DIR/venv/bin/activate"
python3 "$SCRIPT_DIR/listener.py" >> "$LOGFILE" 2>&1
