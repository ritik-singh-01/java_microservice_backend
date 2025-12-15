# AWS EC2 Deployment Guide - Designation Service MongoDB

## Overview

This guide walks you through deploying the `designation-service-mongo` application on AWS EC2 t2.micro instance with Confluent Kafka and MongoDB.

## AWS Resources Required

- **EC2 Instance**: t2.micro (1 vCPU, 1GB RAM)
- **OS**: Amazon Linux 2 or Ubuntu 20.04/22.04 LTS
- **Storage**: Minimum 8GB, Recommended 16GB or higher
- **Security Group**: Configure inbound rules (detailed below)
- **Elastic IP**: (Optional but recommended for production)

## Prerequisites

1. AWS Account with EC2 access
2. SSH key pair created in AWS
3. Basic knowledge of SSH and Linux commands

## Step-by-Step Deployment

### Step 1: Launch EC2 Instance

1. **Go to AWS Console ’ EC2 ’ Launch Instance**

2. **Configure Instance:**
   - Name: `designation-service-mongo`
   - AMI: Amazon Linux 2 or Ubuntu Server 22.04 LTS
   - Instance Type: t2.micro (1 vCPU, 1GB RAM)
   - Key Pair: Select or create new
   - Storage: 16GB gp3 (minimum 8GB)

3. **Configure Security Group:**

| Type | Protocol | Port Range | Source | Description |
|------|----------|------------|--------|-------------|
| SSH | TCP | 22 | Your IP | SSH access |
| Custom TCP | TCP | 6003 | 0.0.0.0/0 | Application API |
| Custom TCP | TCP | 5000 | Your IP | Prometheus Metrics (optional) |

For additional access (if needed):
| Type | Protocol | Port Range | Source | Description |
|------|----------|------------|--------|-------------|
| Custom TCP | TCP | 27017 | Your IP | MongoDB (dev only) |
| Custom TCP | TCP | 9092 | Your IP | Kafka (dev only) |

**Security Note**: For production, restrict 0.0.0.0/0 to specific IPs or use a load balancer.

4. **Launch the instance** and wait for it to start

### Step 2: Connect to EC2 Instance

```bash
# From your local machine
chmod 400 your-key.pem
ssh -i your-key.pem ec2-user@<EC2-PUBLIC-IP>

# For Ubuntu, use:
ssh -i your-key.pem ubuntu@<EC2-PUBLIC-IP>
```

### Step 3: Run Automated Setup Script

```bash
# Download and run the setup script
curl -o aws-setup.sh https://raw.githubusercontent.com/Software-Mathematics/UserManagement/main/designation-service-mongo/aws-setup.sh

# Or if you have the file locally, upload it:
# scp -i your-key.pem aws-setup.sh ec2-user@<EC2-PUBLIC-IP>:~/

# Make it executable and run
chmod +x aws-setup.sh
./aws-setup.sh

# After script completes, log out and back in for docker group to take effect
exit
ssh -i your-key.pem ec2-user@<EC2-PUBLIC-IP>
```

**What the script does:**
- Updates system packages
- Installs Docker and Docker Compose
- Installs Git and utilities
- Configures 2GB swap space
- Optimizes system settings for limited resources
- Creates project directory

### Step 4: Clone Repositories

```bash
cd /opt/designation-service

# Clone all three repositories
git clone https://github.com/Software-Mathematics/common-data-mongo.git
git clone https://github.com/Software-Mathematics/common-util-mongo.git
git clone https://github.com/Software-Mathematics/UserManagement.git

# Navigate to service directory
cd UserManagement/designation-service-mongo
```

### Step 5: Configure Environment

```bash
# Copy environment template
cp .env.example .env

# Edit environment variables
nano .env
```

**Important Configuration:**
```env
# Update MongoDB credentials (REQUIRED for production)
MONGO_ROOT_USERNAME=your_admin_user
MONGO_ROOT_PASSWORD=your_secure_password

# Application port
SM_APP_PORT=6003

# Kafka configuration (default is fine for single instance)
BOOTSTRAP_SERVER=kafka:29092

# Configure your tenants as needed
DEFAULT_TENANT=default
DEFAULT_TENANT_URI=mongodb://your_admin_user:your_secure_password@mongodb:27017/defaultdb?authSource=admin
DEFAULT_TENANT_DB=defaultdb

# Repeat for other tenants...
```

Save and exit (Ctrl+X, then Y, then Enter)

### Step 6: Build and Deploy

```bash
# Build all services (this will take 10-15 minutes on t2.micro)
docker-compose -f docker-compose.aws.yml build

# Start all services
docker-compose -f docker-compose.aws.yml up -d

# Monitor the startup (Ctrl+C to exit logs, services keep running)
docker-compose -f docker-compose.aws.yml logs -f
```

### Step 7: Verify Deployment

```bash
# Check all services are running
docker-compose -f docker-compose.aws.yml ps

# Check application health
curl http://localhost:6003/actuator/health

# From your local machine, test external access
curl http://<EC2-PUBLIC-IP>:6003/actuator/health

# View logs
docker-compose -f docker-compose.aws.yml logs -f designation-service
```

## Resource Optimization for t2.micro

The `docker-compose.aws.yml` file is optimized for t2.micro with:

### Memory Limits:
- Zookeeper: 300MB max
- Kafka: 350MB max
- MongoDB: 300MB max (with 256MB cache)
- Designation Service: 350MB max

### JVM Settings:
```
-Xms128m -Xmx256m -XX:+UseSerialGC -XX:MaxMetaspaceSize=64m
```

### Total Memory Usage:
- Docker Services: ~1.2GB
- System: ~200MB
- Swap: 2GB (for overflow)

## Monitoring and Maintenance

### View System Resources

```bash
# Overall system stats
htop

# Docker container stats
docker stats

# Disk usage
df -h
docker system df

# Memory and swap
free -h
```

### Service Management

```bash
# Stop all services
docker-compose -f docker-compose.aws.yml down

# Restart a specific service
docker-compose -f docker-compose.aws.yml restart designation-service

# View logs
docker-compose -f docker-compose.aws.yml logs -f designation-service
docker-compose -f docker-compose.aws.yml logs -f kafka
docker-compose -f docker-compose.aws.yml logs -f mongodb

# Execute commands in container
docker-compose -f docker-compose.aws.yml exec designation-service bash
docker-compose -f docker-compose.aws.yml exec mongodb mongosh -u admin -p admin123
```

### Clean Up Resources

```bash
# Remove unused Docker images
docker image prune -a

# Remove unused volumes (CAUTION: Deletes data)
docker volume prune

# Full cleanup (CAUTION)
docker system prune -a --volumes
```

## Backup and Recovery

### MongoDB Backup

```bash
# Backup all databases
docker-compose -f docker-compose.aws.yml exec mongodb mongodump --username admin --password admin123 --authenticationDatabase admin --out /backup

# Copy backup to host
docker cp mongodb:/backup ./mongodb-backup-$(date +%Y%m%d)

# Download to local machine
scp -i your-key.pem -r ec2-user@<EC2-PUBLIC-IP>:/opt/designation-service/mongodb-backup-* ./
```

### MongoDB Restore

```bash
# Upload backup to EC2
scp -i your-key.pem -r ./mongodb-backup-* ec2-user@<EC2-PUBLIC-IP>:/opt/designation-service/

# Copy to container
docker cp mongodb-backup-20231205 mongodb:/restore

# Restore
docker-compose -f docker-compose.aws.yml exec mongodb mongorestore --username admin --password admin123 --authenticationDatabase admin /restore
```

### Application Data Volumes

```bash
# Backup volumes
docker run --rm -v designation-service-mongo_mongodb-data:/data -v $(pwd):/backup ubuntu tar czf /backup/mongodb-data.tar.gz /data
docker run --rm -v designation-service-mongo_kafka-data:/data -v $(pwd):/backup ubuntu tar czf /backup/kafka-data.tar.gz /data
```

## Troubleshooting

### Service Won't Start / Out of Memory

```bash
# Check memory usage
free -h
docker stats

# Stop unnecessary services temporarily
docker-compose -f docker-compose.aws.yml stop kafka-ui mongo-express

# Increase swap if needed
sudo dd if=/dev/zero of=/swapfile2 bs=1M count=2048
sudo chmod 600 /swapfile2
sudo mkswap /swapfile2
sudo swapon /swapfile2
```

### Build Timeout / Slow Build

```bash
# Increase build timeout
COMPOSE_HTTP_TIMEOUT=600 docker-compose -f docker-compose.aws.yml build

# Build with less parallelism
docker-compose -f docker-compose.aws.yml build --parallel 1
```

### Connection Refused / Can't Access Service

```bash
# Check if service is running
docker-compose -f docker-compose.aws.yml ps

# Check Security Group in AWS Console
# Ensure port 6003 is open to 0.0.0.0/0 or your IP

# Check firewall on EC2 (if applicable)
sudo iptables -L

# Test from inside EC2
curl http://localhost:6003/actuator/health

# Check application logs
docker-compose -f docker-compose.aws.yml logs designation-service | tail -100
```

### Kafka Issues

```bash
# Check Kafka logs
docker-compose -f docker-compose.aws.yml logs kafka

# List topics
docker-compose -f docker-compose.aws.yml exec kafka kafka-topics --list --bootstrap-server localhost:9092

# Test Kafka connectivity
docker-compose -f docker-compose.aws.yml exec kafka kafka-broker-api-versions --bootstrap-server localhost:9092
```

### MongoDB Connection Issues

```bash
# Check MongoDB logs
docker-compose -f docker-compose.aws.yml logs mongodb

# Test connection
docker-compose -f docker-compose.aws.yml exec mongodb mongosh -u admin -p admin123

# Check databases
docker-compose -f docker-compose.aws.yml exec mongodb mongosh -u admin -p admin123 --eval "show dbs"
```

### Disk Space Full

```bash
# Check disk usage
df -h
docker system df

# Clean up
docker system prune -a
docker volume prune  # CAUTION: deletes unused volumes

# Check logs size
du -sh /var/lib/docker/containers/*/*-json.log

# Rotate logs
sudo truncate -s 0 /var/lib/docker/containers/*/*-json.log
```

## Performance Optimization

### For Better Performance on t2.micro

1. **Use t2.small or t3.small** if budget allows (2GB RAM)
2. **Enable EBS optimization** for better I/O
3. **Use gp3 volumes** instead of gp2
4. **Increase swap to 4GB** if experiencing OOM

```bash
# Increase swap
sudo swapoff /swapfile
sudo dd if=/dev/zero of=/swapfile bs=1M count=4096
sudo chmod 600 /swapfile
sudo mkswap /swapfile
sudo swapon /swapfile
```

### Enable Docker Logging Limits

Add to docker-compose.aws.yml for each service:
```yaml
logging:
  driver: "json-file"
  options:
    max-size: "10m"
    max-file: "3"
```

## Cost Optimization

### t2.micro Free Tier
- 750 hours/month free for first 12 months
- After free tier: ~$8-10/month

### Storage Costs
- 16GB gp3: ~$1.28/month
- Snapshots: ~$0.05/GB/month

### Data Transfer
- First 1GB free, then $0.09/GB

### Estimated Monthly Cost
- t2.micro: $8-10 (after free tier)
- EBS 16GB: $1.28
- Data transfer (estimated): $2-5
- **Total: ~$11-16/month**

## Production Best Practices

### 1. Use Elastic IP
```bash
# Allocate and associate in AWS Console
# EC2 ’ Elastic IPs ’ Allocate ’ Associate with instance
```

### 2. Enable CloudWatch Monitoring
```bash
# Install CloudWatch agent
sudo yum install amazon-cloudwatch-agent  # Amazon Linux
sudo apt-get install amazon-cloudwatch-agent  # Ubuntu
```

### 3. Automated Backups
```bash
# Create cron job for daily backups
crontab -e

# Add line:
0 2 * * * /opt/designation-service/backup.sh
```

### 4. Use AWS Secrets Manager
Instead of plain text passwords in .env, use AWS Secrets Manager

### 5. Set Up Application Load Balancer
For production with multiple instances

### 6. Enable HTTPS
Use AWS Certificate Manager + Application Load Balancer

## Updating the Application

```bash
# Pull latest code
cd /opt/designation-service/UserManagement
git pull origin main

# Rebuild and redeploy
cd designation-service-mongo
docker-compose -f docker-compose.aws.yml down
docker-compose -f docker-compose.aws.yml build --no-cache
docker-compose -f docker-compose.aws.yml up -d

# Verify
docker-compose -f docker-compose.aws.yml logs -f designation-service
```

## Auto-Start on Reboot

```bash
# Enable Docker to start on boot
sudo systemctl enable docker

# Services will auto-start due to restart: unless-stopped in docker-compose
```

## Accessing Services

From your local machine:

```bash
# Health check
curl http://<EC2-PUBLIC-IP>:6003/actuator/health

# Swagger UI (if enabled)
http://<EC2-PUBLIC-IP>:6003/swagger-ui.html

# Prometheus metrics
curl http://<EC2-PUBLIC-IP>:5000/metrics
```

## Support and Resources

- AWS EC2 Documentation: https://docs.aws.amazon.com/ec2/
- Docker Documentation: https://docs.docker.com/
- Troubleshooting: See DOCKER_README.md

## Security Checklist

- [ ] Changed default MongoDB credentials
- [ ] Configured Security Group with minimal access
- [ ] Using Elastic IP or domain name
- [ ] Regular backups configured
- [ ] Monitoring set up
- [ ] SSL/TLS enabled (for production)
- [ ] Secrets stored securely
- [ ] Regular system updates scheduled

## Contact

For issues and questions, contact: yuvraj.g@softwaremathematics.com
