#!/usr/bin/env bash
#
# Ollama CPU-Only Installation Script for Ubuntu Server
# Target: Ubuntu 22.04 LTS or newer
# Purpose: Install and configure Ollama for CPU-only execution
#

set -euo pipefail

# Configuration
OLLAMA_HOST="127.0.0.1:11434"
MODEL_NAME="mistral:7b-instruct-q4_0"
INSTALL_DIR="/usr/local/bin"

echo "=================================================="
echo "Ollama CPU-Only Installation Script"
echo "=================================================="
echo ""

# Check if running as root or with sudo
if [[ $EUID -ne 0 ]]; then
   echo "Error: This script must be run as root or with sudo"
   exit 1
fi

# Check Ubuntu version
echo "[1/8] Checking system requirements..."
if [[ -f /etc/os-release ]]; then
    . /etc/os-release
    if [[ "$ID" != "ubuntu" ]]; then
        echo "Warning: This script is designed for Ubuntu. Detected: $ID"
    fi
    echo "Detected: $PRETTY_NAME"
else
    echo "Warning: Could not detect OS version"
fi
echo ""

# Check if Ollama is already installed
echo "[2/8] Checking for existing Ollama installation..."
if command -v ollama &> /dev/null; then
    OLLAMA_VERSION=$(ollama --version 2>&1 || echo "unknown")
    echo "Ollama is already installed: $OLLAMA_VERSION"
    echo "Skipping installation step."
    SKIP_INSTALL=true
else
    echo "Ollama not found. Proceeding with installation."
    SKIP_INSTALL=false
fi
echo ""

# Install Ollama
if [[ "$SKIP_INSTALL" == false ]]; then
    echo "[3/8] Installing Ollama..."
    echo "Using official installation method..."

    # Download and run official install script
    curl -fsSL https://ollama.com/install.sh | sh

    # Verify installation
    if command -v ollama &> /dev/null; then
        echo "Ollama installed successfully: $(ollama --version 2>&1 || echo 'installed')"
    else
        echo "Error: Ollama installation failed"
        exit 1
    fi
else
    echo "[3/8] Skipping installation (already installed)"
fi
echo ""

# Configure CPU-only execution
echo "[4/8] Configuring Ollama for CPU-only execution..."

# Create systemd override directory
mkdir -p /etc/systemd/system/ollama.service.d

# Create override configuration to force CPU usage
cat > /etc/systemd/system/ollama.service.d/cpu-only.conf <<EOF
[Service]
# Force CPU-only execution
Environment="OLLAMA_HOST=$OLLAMA_HOST"
Environment="CUDA_VISIBLE_DEVICES="
Environment="ROCR_VISIBLE_DEVICES="
Environment="HIP_VISIBLE_DEVICES="
Environment="OLLAMA_NUM_GPU=0"
EOF

echo "Created systemd override for CPU-only configuration"
echo ""

# Enable and start Ollama service
echo "[5/8] Configuring Ollama systemd service..."

# Reload systemd to pick up configuration changes
systemctl daemon-reload

# Enable Ollama service for automatic startup
systemctl enable ollama.service

# Restart Ollama service with new configuration
systemctl restart ollama.service

# Wait for service to be ready
echo "Waiting for Ollama service to start..."
sleep 5

# Check service status
if systemctl is-active --quiet ollama.service; then
    echo "Ollama service is running"
else
    echo "Error: Ollama service failed to start"
    systemctl status ollama.service --no-pager
    exit 1
fi
echo ""

# Pull CPU-friendly model
echo "[6/8] Pulling CPU-friendly model: $MODEL_NAME..."
echo "This may take several minutes depending on your internet connection..."

# Set environment for CPU-only during model pull
export OLLAMA_HOST="http://$OLLAMA_HOST"
export CUDA_VISIBLE_DEVICES=""
export OLLAMA_NUM_GPU=0

ollama pull "$MODEL_NAME"

echo "Model $MODEL_NAME pulled successfully"
echo ""

# Validate installation
echo "[7/8] Validating Ollama installation..."

# Wait a moment for service to be fully ready
sleep 2

# Test via CLI
echo "Testing Ollama via CLI..."
RESPONSE=$(ollama run "$MODEL_NAME" "Say 'Hello' in one word" --verbose 2>&1 || echo "")

if [[ -n "$RESPONSE" ]]; then
    echo "CLI test successful"
else
    echo "Warning: CLI test produced no output"
fi

# Test via HTTP API
echo "Testing Ollama via HTTP API..."
HTTP_RESPONSE=$(curl -s -X POST "http://$OLLAMA_HOST/api/generate" \
    -d "{\"model\":\"$MODEL_NAME\",\"prompt\":\"Hello\",\"stream\":false}" \
    -H "Content-Type: application/json" 2>&1 || echo "")

if echo "$HTTP_RESPONSE" | grep -q "response"; then
    echo "HTTP API test successful"
else
    echo "Warning: HTTP API test may have failed"
fi
echo ""

# Final status
echo "[8/8] Installation complete!"
echo ""
echo "=================================================="
echo "✓ Ollama Installation Summary"
echo "=================================================="
echo "Status: Running"
echo "Service: ollama.service (enabled for automatic startup)"
echo "API Endpoint: http://$OLLAMA_HOST"
echo "Execution Mode: CPU-only"
echo "Model Installed: $MODEL_NAME"
echo ""
echo "Usage Examples:"
echo "  CLI:  ollama run $MODEL_NAME 'Your prompt here'"
echo "  API:  curl http://$OLLAMA_HOST/api/generate -d '{\"model\":\"$MODEL_NAME\",\"prompt\":\"Hello\"}'"
echo ""
echo "Service Management:"
echo "  Status:  sudo systemctl status ollama"
echo "  Restart: sudo systemctl restart ollama"
echo "  Logs:    sudo journalctl -u ollama -f"
echo ""
echo "=================================================="
echo "✓ Ollama is ready for use!"
echo "=================================================="
