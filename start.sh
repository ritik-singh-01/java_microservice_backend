#!/bin/bash

# Designation Service MongoDB - Quick Start Script
# This script helps you quickly set up and start the application

set -e

echo "========================================="
echo "Designation Service MongoDB - Quick Start"
echo "========================================="
echo ""

# Check if Docker is running
if ! docker info > /dev/null 2>&1; then
    echo "ERROR: Docker is not running. Please start Docker and try again."
    exit 1
fi

# Check if docker-compose is available
if ! command -v docker-compose &> /dev/null; then
    echo "ERROR: docker-compose is not installed. Please install it and try again."
    exit 1
fi

# Check if .env file exists
if [ ! -f .env ]; then
    echo "INFO: .env file not found. Creating from .env.example..."
    cp .env.example .env
    echo "IMPORTANT: Please review and update .env file with your configuration."
    echo "Press ENTER to continue with default values or Ctrl+C to exit and configure..."
    read
fi

echo "Step 1: Cleaning up any existing containers..."
docker-compose down -v 2>/dev/null || true

echo ""
echo "Step 2: Building Docker images (this may take several minutes)..."
docker-compose build --no-cache

echo ""
echo "Step 3: Starting services..."
docker-compose up -d

echo ""
echo "Step 4: Waiting for services to be healthy..."
echo "This may take up to 2 minutes..."

# Wait for services
sleep 30

# Check health
MAX_RETRIES=30
RETRY_COUNT=0

while [ $RETRY_COUNT -lt $MAX_RETRIES ]; do
    if docker-compose exec -T designation-service curl -f http://localhost:6003/actuator/health > /dev/null 2>&1; then
        echo ""
        echo "SUCCESS! All services are running."
        break
    fi

    RETRY_COUNT=$((RETRY_COUNT + 1))
    echo -n "."
    sleep 5
done

if [ $RETRY_COUNT -eq $MAX_RETRIES ]; then
    echo ""
    echo "WARNING: Service health check timed out. Check logs with: docker-compose logs -f"
fi

echo ""
echo "========================================="
echo "Services Status:"
echo "========================================="
docker-compose ps

echo ""
echo "========================================="
echo "Access Points:"
echo "========================================="
echo "Designation Service:  http://localhost:6003"
echo "Swagger UI:           http://localhost:6003/swagger-ui.html"
echo "Health Check:         http://localhost:6003/actuator/health"
echo "Prometheus Metrics:   http://localhost:5000/metrics"
echo "Kafka UI:             http://localhost:8080"
echo "Mongo Express:        http://localhost:8081"
echo ""
echo "MongoDB Connection:   mongodb://admin:admin123@localhost:27017"
echo "Kafka Bootstrap:      localhost:9092"
echo ""
echo "========================================="
echo "Useful Commands:"
echo "========================================="
echo "View logs:            docker-compose logs -f designation-service"
echo "Stop services:        docker-compose down"
echo "Restart service:      docker-compose restart designation-service"
echo "Check status:         docker-compose ps"
echo ""
echo "For more information, see DOCKER_README.md"
echo "========================================="
