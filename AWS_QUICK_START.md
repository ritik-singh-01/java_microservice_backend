# AWS Quick Start Guide - Designation Service MongoDB

## TL;DR - Get Running in 10 Minutes

### 1. Launch EC2 Instance (AWS Console)
- Instance Type: **t2.micro**
- AMI: **Amazon Linux 2** or **Ubuntu 22.04 LTS**
- Storage: **16GB**
- Security Group: Open ports **22** (SSH) and **6003** (API)
- Download your **.pem** key

### 2. Connect to EC2
```bash
chmod 400 your-key.pem
ssh -i your-key.pem ec2-user@<EC2-PUBLIC-IP>
```

### 3. Run One-Line Setup
```bash
curl -fsSL https://raw.githubusercontent.com/Software-Mathematics/UserManagement/main/designation-service-mongo/aws-setup.sh | bash
```

### 4. Log Out and Back In
```bash
exit
ssh -i your-key.pem ec2-user@<EC2-PUBLIC-IP>
```

### 5. Deploy Application
```bash
cd /opt/designation-service
curl -fsSL https://raw.githubusercontent.com/Software-Mathematics/UserManagement/main/designation-service-mongo/deploy-aws.sh -o deploy-aws.sh
chmod +x deploy-aws.sh
./deploy-aws.sh
```

### 6. Test
```bash
# From EC2
curl http://localhost:6003/actuator/health

# From your machine
curl http://<EC2-PUBLIC-IP>:6003/actuator/health
```

**Done!** Your service is running at `http://<EC2-PUBLIC-IP>:6003`

---

## Manual Deployment Steps

If you prefer manual control:

### On EC2 Instance:

```bash
# 1. Update system
sudo yum update -y  # Amazon Linux
# OR
sudo apt-get update && sudo apt-get upgrade -y  # Ubuntu

# 2. Install Docker
sudo yum install -y docker  # Amazon Linux
sudo service docker start
sudo usermod -a -G docker ec2-user
# OR
curl -fsSL https://get.docker.com | sh  # Ubuntu
sudo usermod -aG docker ubuntu

# 3. Install Docker Compose
sudo curl -L "https://github.com/docker/compose/releases/latest/download/docker-compose-$(uname -s)-$(uname -m)" -o /usr/local/bin/docker-compose
sudo chmod +x /usr/local/bin/docker-compose

# 4. Install Git
sudo yum install -y git  # Amazon Linux
# OR
sudo apt-get install -y git  # Ubuntu

# 5. Configure Swap (Important for t2.micro!)
sudo dd if=/dev/zero of=/swapfile bs=1M count=2048
sudo chmod 600 /swapfile
sudo mkswap /swapfile
sudo swapon /swapfile
echo '/swapfile none swap sw 0 0' | sudo tee -a /etc/fstab

# 6. Log out and back in
exit
ssh -i your-key.pem ec2-user@<EC2-PUBLIC-IP>

# 7. Clone repositories
cd /opt
sudo mkdir designation-service
sudo chown $USER:$USER designation-service
cd designation-service

git clone https://github.com/Software-Mathematics/common-data-mongo.git
git clone https://github.com/Software-Mathematics/common-util-mongo.git
git clone https://github.com/Software-Mathematics/UserManagement.git

# 8. Configure and deploy
cd UserManagement/designation-service-mongo
cp .env.example .env
nano .env  # Edit as needed

# 9. Build and run
docker-compose -f docker-compose.aws.yml build
docker-compose -f docker-compose.aws.yml up -d

# 10. Check logs
docker-compose -f docker-compose.aws.yml logs -f
```

---

## Common Commands

```bash
# Navigate to project
cd /opt/designation-service/UserManagement/designation-service-mongo

# Check status
docker-compose -f docker-compose.aws.yml ps

# View logs
docker-compose -f docker-compose.aws.yml logs -f designation-service

# Restart service
docker-compose -f docker-compose.aws.yml restart designation-service

# Stop all
docker-compose -f docker-compose.aws.yml down

# Start all
docker-compose -f docker-compose.aws.yml up -d

# Rebuild
docker-compose -f docker-compose.aws.yml build --no-cache
docker-compose -f docker-compose.aws.yml up -d

# Monitor resources
docker stats
htop
free -h
```

---

## Troubleshooting

### Service won't start?
```bash
# Check memory
free -h

# Check logs
docker-compose -f docker-compose.aws.yml logs designation-service

# Restart
docker-compose -f docker-compose.aws.yml restart designation-service
```

### Can't access from internet?
1. Check Security Group in AWS Console
2. Ensure port 6003 is open to 0.0.0.0/0
3. Test from EC2: `curl http://localhost:6003/actuator/health`

### Out of memory?
```bash
# Check swap
free -h

# Increase swap if needed
sudo swapoff /swapfile
sudo dd if=/dev/zero of=/swapfile bs=1M count=4096
sudo mkswap /swapfile
sudo swapon /swapfile
```

### Build fails?
```bash
# Increase timeout
COMPOSE_HTTP_TIMEOUT=600 docker-compose -f docker-compose.aws.yml build

# Clean and rebuild
docker system prune -a
docker-compose -f docker-compose.aws.yml build --no-cache
```

---

## Security Checklist

- [ ] Change MongoDB password in .env
- [ ] Restrict Security Group (not 0.0.0.0/0 for production)
- [ ] Use Elastic IP
- [ ] Set up backups
- [ ] Enable HTTPS (use ALB + ACM)
- [ ] Regular updates: `sudo yum update -y`

---

## URLs & Ports

| Service | URL | Port |
|---------|-----|------|
| Application API | http://EC2-IP:6003 | 6003 |
| Health Check | http://EC2-IP:6003/actuator/health | 6003 |
| Swagger UI | http://EC2-IP:6003/swagger-ui.html | 6003 |
| Prometheus Metrics | http://EC2-IP:5000/metrics | 5000 |

---

## Costs (After Free Tier)

- t2.micro: ~$8-10/month
- EBS 16GB: ~$1.28/month
- Data transfer: ~$2-5/month
- **Total: ~$11-16/month**

---

## Need Help?

- Full documentation: [AWS_DEPLOYMENT.md](AWS_DEPLOYMENT.md)
- Docker guide: [DOCKER_README.md](DOCKER_README.md)
- Contact: yuvraj.g@softwaremathematics.com
