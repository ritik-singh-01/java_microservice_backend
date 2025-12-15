#!/bin/bash

# AWS EC2 Deployment Script - Designation Service MongoDB
# Run this script on your EC2 instance after setup is complete

set -e

echo "==========================================="
echo "Deploying Designation Service on AWS EC2"
echo "==========================================="
echo ""

# Check if running on EC2
if [ ! -d "/opt/designation-service" ]; then
    echo "ERROR: /opt/designation-service directory not found"
    echo "Please run aws-setup.sh first"
    exit 1
fi

# Check if docker is installed
if ! command -v docker &> /dev/null; then
    echo "ERROR: Docker is not installed"
    echo "Please run aws-setup.sh first"
    exit 1
fi

# Check if docker-compose is installed
if ! command -v docker-compose &> /dev/null; then
    echo "ERROR: docker-compose is not installed"
    echo "Please run aws-setup.sh first"
    exit 1
fi

cd /opt/designation-service

# Clone repositories if not already cloned
echo "Step 1: Checking repositories..."

if [ ! -d "common-data-mongo" ]; then
    echo "Cloning common-data-mongo..."
    git clone https://github.com/Software-Mathematics/common-data-mongo.git
else
    echo "common-data-mongo already exists, pulling latest changes..."
    cd common-data-mongo && git pull origin main && cd ..
fi

if [ ! -d "common-util-mongo" ]; then
    echo "Cloning common-util-mongo..."
    git clone https://github.com/Software-Mathematics/common-util-mongo.git
else
    echo "common-util-mongo already exists, pulling latest changes..."
    cd common-util-mongo && git pull origin main && cd ..
fi

if [ ! -d "UserManagement" ]; then
    echo "Cloning UserManagement..."
    git clone https://github.com/Software-Mathematics/UserManagement.git
else
    echo "UserManagement already exists, pulling latest changes..."
    cd UserManagement && git pull origin main && cd ..
fi

# Navigate to service directory
cd UserManagement/designation-service-mongo

# Check if .env exists
echo ""
echo "Step 2: Configuring environment..."
if [ ! -f .env ]; then
    echo "Creating .env from .env.example..."
    cp .env.example .env
    echo ""
    echo "IMPORTANT: Default configuration created!"
    echo "For production, please edit .env and update:"
    echo "  - MongoDB credentials (MONGO_ROOT_USERNAME, MONGO_ROOT_PASSWORD)"
    echo "  - Tenant configurations"
    echo ""
    read -p "Do you want to edit .env now? (y/n) " -n 1 -r
    echo
    if [[ $REPLY =~ ^[Yy]$ ]]; then
        nano .env
    fi
else
    echo ".env already exists"
fi

# Stop any running services
echo ""
echo "Step 3: Stopping any running services..."
docker-compose -f docker-compose.aws.yml down 2>/dev/null || true

# Clean up old images (optional)
read -p "Do you want to clean up old Docker images? (y/n) " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
    echo "Cleaning up old images..."
    docker image prune -a -f
fi

# Build services
echo ""
echo "Step 4: Building Docker images..."
echo "This will take 10-15 minutes on t2.micro. Please be patient..."
echo ""

COMPOSE_HTTP_TIMEOUT=600 docker-compose -f docker-compose.aws.yml build

# Start services
echo ""
echo "Step 5: Starting services..."
docker-compose -f docker-compose.aws.yml up -d

# Wait for services to be healthy
echo ""
echo "Step 6: Waiting for services to be healthy..."
echo "This may take up to 3 minutes..."
echo ""

MAX_RETRIES=36
RETRY_COUNT=0
HEALTH_OK=false

while [ $RETRY_COUNT -lt $MAX_RETRIES ]; do
    sleep 5

    # Check if designation-service is healthy
    if docker-compose -f docker-compose.aws.yml exec -T designation-service curl -f http://localhost:6003/actuator/health > /dev/null 2>&1; then
        HEALTH_OK=true
        break
    fi

    RETRY_COUNT=$((RETRY_COUNT + 1))
    echo -n "."
done

echo ""

if [ "$HEALTH_OK" = true ]; then
    echo ""
    echo "==========================================="
    echo "SUCCESS! Deployment Complete!"
    echo "==========================================="
else
    echo ""
    echo "==========================================="
    echo "WARNING: Service health check timed out"
    echo "==========================================="
    echo "This is normal on t2.micro. Check logs:"
    echo "  docker-compose -f docker-compose.aws.yml logs -f designation-service"
fi

# Get EC2 public IP
echo ""
echo "Getting EC2 public IP..."
PUBLIC_IP=$(curl -s http://169.254.169.254/latest/meta-data/public-ipv4 2>/dev/null || echo "Unable to retrieve")

echo ""
echo "==========================================="
echo "Services Status:"
echo "==========================================="
docker-compose -f docker-compose.aws.yml ps

echo ""
echo "==========================================="
echo "Access Information:"
echo "==========================================="
echo "EC2 Public IP:        $PUBLIC_IP"
echo ""
echo "External Access:"
echo "  Application API:    http://$PUBLIC_IP:6003"
echo "  Health Check:       http://$PUBLIC_IP:6003/actuator/health"
echo "  Swagger UI:         http://$PUBLIC_IP:6003/swagger-ui.html"
echo "  Prometheus Metrics: http://$PUBLIC_IP:5000/metrics"
echo ""
echo "Internal (from EC2):"
echo "  Application:        http://localhost:6003"
echo "  MongoDB:            mongodb://admin:admin123@localhost:27017"
echo "  Kafka:              localhost:9092"
echo ""
echo "==========================================="
echo "Useful Commands:"
echo "==========================================="
echo "View logs:           docker-compose -f docker-compose.aws.yml logs -f designation-service"
echo "Stop services:       docker-compose -f docker-compose.aws.yml down"
echo "Restart service:     docker-compose -f docker-compose.aws.yml restart designation-service"
echo "Check status:        docker-compose -f docker-compose.aws.yml ps"
echo "Monitor resources:   docker stats"
echo "System resources:    htop"
echo ""
echo "==========================================="
echo "Testing:"
echo "==========================================="
echo "From EC2:"
echo "  curl http://localhost:6003/actuator/health"
echo ""
echo "From your local machine:"
echo "  curl http://$PUBLIC_IP:6003/actuator/health"
echo ""
echo "==========================================="
echo "IMPORTANT: Security Group Configuration"
echo "==========================================="
echo "Make sure port 6003 is open in your AWS Security Group"
echo "AWS Console ’ EC2 ’ Security Groups ’ Edit Inbound Rules"
echo "Add rule: Custom TCP, Port 6003, Source: 0.0.0.0/0"
echo "==========================================="
echo ""
echo "For more information, see AWS_DEPLOYMENT.md"
