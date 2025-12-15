#!/bin/bash

# AWS EC2 Setup Script for Designation Service MongoDB
# This script sets up Docker, Docker Compose, and deploys the application on EC2
# Tested on: Amazon Linux 2, Ubuntu 20.04/22.04

set -e

echo "==========================================="
echo "AWS EC2 Setup - Designation Service MongoDB"
echo "==========================================="
echo ""

# Detect OS
if [ -f /etc/os-release ]; then
    . /etc/os-release
    OS=$ID
else
    echo "ERROR: Cannot detect OS"
    exit 1
fi

echo "Detected OS: $OS"
echo ""

# Update system
echo "Step 1: Updating system packages..."
if [ "$OS" = "amzn" ] || [ "$OS" = "rhel" ] || [ "$OS" = "centos" ]; then
    sudo yum update -y
elif [ "$OS" = "ubuntu" ] || [ "$OS" = "debian" ]; then
    sudo apt-get update -y
    sudo apt-get upgrade -y
fi

# Install Docker
echo ""
echo "Step 2: Installing Docker..."

if [ "$OS" = "amzn" ]; then
    # Amazon Linux 2
    sudo yum install -y docker
    sudo service docker start
    sudo usermod -a -G docker ec2-user
elif [ "$OS" = "ubuntu" ] || [ "$OS" = "debian" ]; then
    # Ubuntu/Debian
    sudo apt-get install -y \
        ca-certificates \
        curl \
        gnupg \
        lsb-release

    # Add Docker's official GPG key
    sudo mkdir -p /etc/apt/keyrings
    curl -fsSL https://download.docker.com/linux/ubuntu/gpg | sudo gpg --dearmor -o /etc/apt/keyrings/docker.gpg

    # Set up repository
    echo \
      "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/ubuntu \
      $(lsb_release -cs) stable" | sudo tee /etc/apt/sources.list.d/docker.list > /dev/null

    # Install Docker
    sudo apt-get update -y
    sudo apt-get install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin

    # Start Docker
    sudo systemctl enable docker
    sudo systemctl start docker

    # Add user to docker group
    sudo usermod -aG docker $USER
fi

# Install Docker Compose
echo ""
echo "Step 3: Installing Docker Compose..."

# Get latest version
DOCKER_COMPOSE_VERSION=$(curl -s https://api.github.com/repos/docker/compose/releases/latest | grep 'tag_name' | cut -d\" -f4)

sudo curl -L "https://github.com/docker/compose/releases/download/${DOCKER_COMPOSE_VERSION}/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
sudo chmod +x /usr/local/bin/docker-compose
sudo ln -sf /usr/local/bin/docker-compose /usr/bin/docker-compose

# Verify installations
echo ""
echo "Step 4: Verifying installations..."
docker --version
docker-compose --version

# Install Git
echo ""
echo "Step 5: Installing Git..."
if [ "$OS" = "amzn" ]; then
    sudo yum install -y git
elif [ "$OS" = "ubuntu" ] || [ "$OS" = "debian" ]; then
    sudo apt-get install -y git
fi

git --version

# Install helpful utilities
echo ""
echo "Step 6: Installing utilities..."
if [ "$OS" = "amzn" ]; then
    sudo yum install -y htop ncdu wget curl
elif [ "$OS" = "ubuntu" ] || [ "$OS" = "debian" ]; then
    sudo apt-get install -y htop ncdu wget curl
fi

# Configure swap for t2.micro (1GB RAM)
echo ""
echo "Step 7: Configuring swap space (2GB)..."
if [ ! -f /swapfile ]; then
    sudo dd if=/dev/zero of=/swapfile bs=1M count=2048
    sudo chmod 600 /swapfile
    sudo mkswap /swapfile
    sudo swapon /swapfile
    echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab
    echo "Swap enabled:"
    free -h
else
    echo "Swap already configured"
fi

# Optimize system for limited resources
echo ""
echo "Step 8: Optimizing system settings..."
echo "vm.swappiness=10" | sudo tee -a /etc/sysctl.conf
echo "vm.vfs_cache_pressure=50" | sudo tee -a /etc/sysctl.conf
sudo sysctl -p

# Create project directory
echo ""
echo "Step 9: Creating project directory..."
sudo mkdir -p /opt/designation-service
sudo chown -R $USER:$USER /opt/designation-service
cd /opt/designation-service

echo ""
echo "==========================================="
echo "Setup Complete!"
echo "==========================================="
echo ""
echo "Next Steps:"
echo "1. Log out and log back in (or run: newgrp docker)"
echo "2. Clone your repositories:"
echo "   cd /opt/designation-service"
echo "   git clone https://github.com/Software-Mathematics/common-data-mongo.git"
echo "   git clone https://github.com/Software-Mathematics/common-util-mongo.git"
echo "   git clone https://github.com/Software-Mathematics/UserManagement.git"
echo ""
echo "3. Navigate to the service directory:"
echo "   cd UserManagement/designation-service-mongo"
echo ""
echo "4. Copy and configure environment:"
echo "   cp .env.example .env"
echo "   nano .env  # Edit as needed"
echo ""
echo "5. Build and run with Docker Compose:"
echo "   docker-compose -f docker-compose.aws.yml build"
echo "   docker-compose -f docker-compose.aws.yml up -d"
echo ""
echo "6. Check logs:"
echo "   docker-compose -f docker-compose.aws.yml logs -f"
echo ""
echo "==========================================="
echo "Important: Configure AWS Security Group"
echo "==========================================="
echo "Open these ports in your EC2 Security Group:"
echo "- 22 (SSH)"
echo "- 6003 (Application)"
echo "- 27017 (MongoDB - only if external access needed)"
echo "- 9092 (Kafka - only if external access needed)"
echo "==========================================="
