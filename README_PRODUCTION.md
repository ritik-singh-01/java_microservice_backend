# Production Deployment - Quick Start Guide

This guide shows you how to deploy the designation-service-mongo application to AWS with Jenkins CI/CD, Grafana monitoring, and Trivy security scanning.

## Architecture

**3 EC2 Instances:**
- **Application Server** (t2.small): Runs designation-service + Kafka + MongoDB
- **Jenkins Server** (t2.medium): CI/CD automation + Trivy security scanning
- **Monitoring Server** (t2.medium): Grafana + Prometheus

**Estimated Cost:** ~$90-100/month (after free tier)

## Prerequisites

### On Your Local Machine

```bash
# 1. Install AWS CLI
# macOS: brew install awscli
# Windows: Download from https://aws.amazon.com/cli/
# Linux: sudo apt install awscli

# 2. Configure AWS credentials
aws configure
# Enter your AWS Access Key ID
# Enter your AWS Secret Access Key
# Default region: us-east-1

# 3. Install Ansible
# macOS: brew install ansible
# Windows WSL: sudo apt install ansible
# Linux: sudo apt install ansible

# 4. Verify installations
aws --version
ansible --version
```

## Step-by-Step Deployment

### Step 1: Set Up AWS Infrastructure

```bash
# From your project directory
cd "c:\ADK Tools\UserManagement\designation-service-mongo"

# Make script executable (Git Bash/WSL on Windows, or Linux/macOS)
chmod +x scripts/setup-aws-infrastructure.sh

# Run the setup script
./scripts/setup-aws-infrastructure.sh
```

**What it does:**
- Creates SSH key pair
- Creates security groups
- Launches 3 EC2 instances
- Displays all IP addresses

**Output example:**
```
Application Server:
  Public IP: 54.123.45.67

Jenkins Server:
  Public IP: 54.123.45.68

Monitoring Server:
  Public IP: 54.123.45.69
```

### Step 2: Update Ansible Inventory

Edit `ansible/inventory/hosts.yml` and replace the placeholder IPs with your actual EC2 IPs:

```yaml
application:
  hosts:
    app-server:
      ansible_host: 54.123.45.67  # Your app server IP

jenkins:
  hosts:
    jenkins-server:
      ansible_host: 54.123.45.68  # Your Jenkins IP

monitoring:
  hosts:
    monitoring-server:
      ansible_host: 54.123.45.69  # Your monitoring IP
```

### Step 3: Set Up All Servers with Ansible

```bash
cd ansible/

# Test connectivity
ansible all -i inventory/hosts.yml -m ping

# Setup all infrastructure (takes 15-20 minutes)
ansible-playbook -i inventory/hosts.yml playbooks/site.yml
```

**What it installs:**
- **Jenkins Server**: Jenkins, Docker, Maven, Trivy, Ansible
- **Monitoring Server**: Prometheus, Grafana, Node Exporter
- **Application Server**: Docker, Docker Compose, repositories, Node Exporter

### Step 4: Configure Jenkins

```bash
# 1. Get Jenkins initial password
ssh -i ~/designation-prod-key.pem ec2-user@<JENKINS_IP>
sudo cat /var/lib/jenkins/secrets/initialAdminPassword
exit
```

**2. Access Jenkins UI:**
- URL: `http://<JENKINS_IP>:8080`
- Enter initial admin password
- Install suggested plugins
- Create admin user

**3. Install additional plugins:**
- Go to: Manage Jenkins → Plugins → Available
- Install:
  - Docker Pipeline
  - SSH Agent
  - Ansible Plugin

**4. Add Credentials:**

Navigate to: Manage Jenkins → Credentials → System → Global credentials

**a. Add Application Server SSH Key:**
- Kind: SSH Username with private key
- ID: `app-server-ssh`
- Username: `ec2-user`
- Private Key: Paste content of `~/designation-prod-key.pem`

**b. Add Application Server IP:**
- Kind: Secret text
- ID: `app-server-ip`
- Secret: `<YOUR_APP_SERVER_IP>`

**5. Create Pipeline Job:**
- New Item → Pipeline
- Name: `designation-service-pipeline`
- Pipeline:
  - Definition: Pipeline script from SCM
  - SCM: Git
  - Repository URL: `https://github.com/Software-Mathematics/UserManagement.git`
  - Branch: `*/main`
  - Script Path: `designation-service-mongo/jenkins/Jenkinsfile`
- Save

### Step 5: Configure Grafana

**1. Access Grafana:**
- URL: `http://<MONITORING_IP>:3000`
- Username: `admin`
- Password: `admin` (change on first login)

**2. Add Prometheus Data Source:**
- Configuration (⚙️) → Data Sources → Add data source
- Select: Prometheus
- URL: `http://localhost:9090`
- Click: Save & Test

**3. Import Dashboards:**

Click **+** → Import → Enter dashboard ID:

| Dashboard | ID | Purpose |
|-----------|-----|---------|
| JVM Metrics | 4701 | Java application metrics |
| Spring Boot 2 | 12900 | Spring Boot application stats |
| MongoDB | 2583 | MongoDB performance |
| Node Exporter | 1860 | System metrics |

### Step 6: Deploy Application from VS Code

```bash
# In VS Code terminal, navigate to project
cd "c:\ADK Tools\UserManagement\designation-service-mongo"

# Stage all production files
git add .

# Commit
git commit -m "Add production deployment configuration"

# Push to GitHub
git push origin main
```

### Step 7: Trigger Jenkins Build

**Option 1: Manual Trigger**
- Go to Jenkins: `http://<JENKINS_IP>:8080`
- Click: `designation-service-pipeline`
- Click: Build Now

**Option 2: Auto-trigger (webhook)**
- Configure GitHub webhook to trigger on push

### Step 8: Monitor Deployment

**Watch Jenkins Pipeline:**
1. Code checkout (3 repositories)
2. Build commons-data-mongo
3. Build commons-util-mongo
4. Build designation-service-mongo
5. Run tests
6. Trivy security scan
7. Build Docker image
8. Scan Docker image
9. Deploy to application server
10. Health check
11. Smoke tests

**Expected duration:** 10-15 minutes

### Step 9: Verify Deployment

```bash
# Check application health
curl http://<APP_IP>:6003/actuator/health

# Access Swagger UI
# Open in browser: http://<APP_IP>:6003/swagger-ui.html
```

**Monitor in Grafana:**
- URL: `http://<MONITORING_IP>:3000`
- View JVM metrics, request counts, response times

## URLs Quick Reference

| Service | URL | Credentials |
|---------|-----|-------------|
| Application API | http://APP_IP:6003 | - |
| Swagger UI | http://APP_IP:6003/swagger-ui.html | - |
| Health Check | http://APP_IP:6003/actuator/health | - |
| Jenkins | http://JENKINS_IP:8080 | admin / (your password) |
| Grafana | http://MONITORING_IP:3000 | admin / (changed password) |
| Prometheus | http://MONITORING_IP:9090 | - |

## Daily Operations

### Deploy New Version

```bash
# From VS Code
git add .
git commit -m "Your changes"
git push origin main

# Jenkins automatically builds and deploys
```

### View Logs

```bash
# Application logs
ssh -i ~/designation-prod-key.pem ec2-user@<APP_IP>
cd /opt/designation-service/UserManagement/designation-service-mongo
docker-compose -f docker-compose.aws.yml logs -f designation-service
```

### Restart Application

```bash
ssh -i ~/designation-prod-key.pem ec2-user@<APP_IP>
cd /opt/designation-service/UserManagement/designation-service-mongo
docker-compose -f docker-compose.aws.yml restart designation-service
```

### Manual Deployment (without Jenkins)

```bash
# From your local machine with Ansible
cd ansible/
ansible-playbook -i inventory/hosts.yml playbooks/deploy-application.yml
```

## Monitoring and Alerts

### Prometheus Queries

Access Prometheus: `http://<MONITORING_IP>:9090`

**Useful queries:**
```
# Memory usage
jvm_memory_used_bytes

# HTTP request rate
rate(http_server_requests_seconds_count[5m])

# MongoDB connections
mongodb_connections{state="current"}

# CPU usage
100 - (avg by (instance) (irate(node_cpu_seconds_total{mode="idle"}[5m])) * 100)
```

### Grafana Dashboards

Pre-configured dashboards show:
- Application health status
- Request/response metrics
- JVM memory and GC
- MongoDB operations
- System CPU, memory, disk
- Kafka metrics

## Security

### Security Scanning with Trivy

Every Jenkins build includes:
1. Filesystem vulnerability scan
2. Dependency vulnerability scan
3. Docker image vulnerability scan

**View reports:**
- Jenkins → designation-service-pipeline → Latest build → Console Output
- Archived artifacts: `trivy-*-report.txt`

### MongoDB Credentials

**Default (CHANGE IN PRODUCTION):**
```
Username: admin
Password: admin123
```

**To change:**
1. Edit: `ansible/inventory/hosts.yml`
2. Update: `mongodb_root_username` and `mongodb_root_password`
3. Re-run: `ansible-playbook -i inventory/hosts.yml playbooks/setup-application.yml`

## Backup and Recovery

### Automated Backups

Set up cron job on application server:

```bash
ssh -i ~/designation-prod-key.pem ec2-user@<APP_IP>

# Create backup script
cat > /home/ec2-user/backup-mongodb.sh << 'EOF'
#!/bin/bash
DATE=$(date +%Y%m%d_%H%M%S)
BACKUP_DIR="/opt/designation-service/backups"
mkdir -p $BACKUP_DIR

cd /opt/designation-service/UserManagement/designation-service-mongo
docker-compose -f docker-compose.aws.yml exec -T mongodb \
  mongodump --username admin --password admin123 \
  --authenticationDatabase admin --out /backup/$DATE

docker cp mongodb:/backup/$DATE $BACKUP_DIR/
aws s3 cp $BACKUP_DIR/$DATE s3://your-bucket/mongodb-backups/$DATE/ --recursive
rm -rf $BACKUP_DIR/$DATE
EOF

chmod +x /home/ec2-user/backup-mongodb.sh

# Add to crontab (daily at 2 AM)
(crontab -l 2>/dev/null; echo "0 2 * * * /home/ec2-user/backup-mongodb.sh") | crontab -
```

### Manual Backup

```bash
ssh -i ~/designation-prod-key.pem ec2-user@<APP_IP>
cd /opt/designation-service/UserManagement/designation-service-mongo

# Backup
docker-compose -f docker-compose.aws.yml exec mongodb \
  mongodump --username admin --password admin123 \
  --authenticationDatabase admin --out /backup

# Copy to local
docker cp mongodb:/backup ./mongodb-backup-$(date +%Y%m%d)
```

## Troubleshooting

### Jenkins Can't Connect to App Server

```bash
# Check security group
# Verify SSH key in Jenkins credentials
# Test manually:
ssh -i ~/designation-prod-key.pem ec2-user@<APP_IP>
```

### Application Won't Start

```bash
# Check logs
ssh -i ~/designation-prod-key.pem ec2-user@<APP_IP>
cd /opt/designation-service/UserManagement/designation-service-mongo
docker-compose -f docker-compose.aws.yml logs designation-service

# Check resources
free -h
docker stats
```

### Prometheus Not Scraping Metrics

```bash
# Check if JMX exporter is accessible
curl http://<APP_IP>:5000/metrics

# Check Prometheus config
ssh -i ~/designation-prod-key.pem ec2-user@<MONITORING_IP>
sudo cat /etc/prometheus/prometheus.yml
```

## Cleanup / Tear Down

```bash
# Terminate all instances
aws ec2 terminate-instances \
  --instance-ids <APP_ID> <JENKINS_ID> <MONITORING_ID> \
  --region us-east-1

# Delete security groups (after instances are terminated)
aws ec2 delete-security-group --group-name designation-app-sg
aws ec2 delete-security-group --group-name designation-jenkins-sg
aws ec2 delete-security-group --group-name designation-monitoring-sg

# Delete key pair
aws ec2 delete-key-pair --key-name designation-prod-key
rm ~/designation-prod-key.pem
```

## Additional Documentation

- [PRODUCTION_DEPLOYMENT.md](PRODUCTION_DEPLOYMENT.md) - Detailed production guide
- [AWS_DEPLOYMENT.md](AWS_DEPLOYMENT.md) - AWS EC2 deployment details
- [DOCKER_README.md](DOCKER_README.md) - Docker configuration

## Support

For issues and questions: yuvraj.g@softwaremathematics.com
