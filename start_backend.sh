#!/bin/bash
# Start the Apple TV Remote backend server

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$SCRIPT_DIR/backend"

# Check if pyatv is installed
if ! python3 -c "import pyatv" 2>/dev/null; then
    echo "Installing dependencies..."
    pip3 install -r requirements.txt
fi

echo "Starting Apple TV Remote Backend..."
python3 server.py
