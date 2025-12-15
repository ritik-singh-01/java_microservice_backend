# Production Deployment Guide - AWS Multi-Instance Architecture

## Architecture Overview

This guide covers deploying the designation-service-mongo application in a production-ready AWS environment with:

- **Application Instance**: EC2 running designation-service-mongo with Kafka, MongoDB, Zookeeper
- **Jenkins Instance**: EC2 for CI/CD automation
- **Monitoring Instance**: EC2 running Grafana + Prometheus
- **Security Scanning**: Trivy integrated in Jenkins pipeline
- **Infrastructure Automation**: Ansible for provisioning and configuration

## AWS Infrastructure Components

### Instance Architecture

```
┌─────────────────────────────────────────────────────────────┐
│                        AWS VPC                               │
│                                                              │
│  ┌──────────────────┐  ┌──────────────────┐                │
│  │  Jenkins Server  │  │  Monitoring      │                │
│  │  (t2.medium)     │  │  (t2.medium)     │                │
│  │  - Jenkins       │  │  - Prometheus    │                │
│  │  - Docker        │  │  - Grafana       │                │
│  │  - Trivy         │  │  - Node Exporter │                │
│  │  - Ansible       │  │                  │                │
│  │  Port: 8080      │  │  Ports: 3000,    │                │
│  │                  │  │         9090     │                │
│  └──────────────────┘  └──────────────────┘                │
│           │                      │                          │
│           └──────────┬───────────┘                          │
│                      │                                      │
│           ┌──────────▼─────────────────┐                   │
│           │  Application Server        │                   │
│           │  (t2.small/medium)         │                   │
│           │  - designation-service     │                   │
│           │  - Kafka + Zookeeper       │                   │
│           │  - MongoDB                 │                   │
│           │  - JMX Exporter            │                   │
│           │  Ports: 6003, 5000         │                   │
│           └────────────────────────────┘                   │
│                                                              │
└─────────────────────────────────────────────────────────────┘
```

### EC2 Instances Required

| Instance Name | Type | vCPU | RAM | Storage | Purpose |
|--------------|------|------|-----|---------|---------|
| designation-app | t2.small | 1 | 2GB | 20GB | Application + Kafka + MongoDB |
| jenkins-server | t2.medium | 2 | 4GB | 30GB | CI/CD + Trivy + Ansible |
| monitoring-server | t2.medium | 2 | 4GB | 20GB | Prometheus + Grafana |

**Note**: For production with higher load, consider t2.medium for application instance.

## Prerequisites

### Local Machine Requirements
- AWS CLI installed and configured
- SSH key pair for EC2 access
- Git with your repositories accessible
- VS Code (for development)

### AWS Account Requirements
- AWS Account with EC2, VPC, Security Groups permissions
- Budget: ~$70-90/month for all instances (after free tier)

## Step-by-Step Deployment

### Phase 1: AWS Infrastructure Setup

#### 1.1 Create VPC and Security Groups

**Security Group: designation-app-sg**
```
Inbound Rules:
- SSH (22) from Jenkins IP
- Application (6003) from 0.0.0.0/0 or ALB
- JMX Metrics (5000) from Monitoring IP
- Kafka (9092) from Jenkins IP (for deployment)
- MongoDB (27017) from Jenkins IP (for deployment)
```

**Security Group: jenkins-sg**
```
Inbound Rules:
- SSH (22) from Your IP
- Jenkins (8080) from Your IP
- HTTP (80) from Your IP (optional)
```

**Security Group: monitoring-sg**
```
Inbound Rules:
- SSH (22) from Your IP
- Grafana (3000) from Your IP
- Prometheus (9090) from Your IP
- Node Exporter (9100) from Application IP
```

#### 1.2 Launch EC2 Instances

Run from your local machine:

```bash
# Set your AWS region
export AWS_REGION=us-east-1

# Create key pair (if not exists)
aws ec2 create-key-pair --key-name designation-prod-key \
  --query 'KeyMaterial' --output text > ~/designation-prod-key.pem
chmod 400 ~/designation-prod-key.pem

# Launch Application Instance
aws ec2 run-instances \
  --image-id ami-0c55b159cbfafe1f0 \
  --instance-type t2.small \
  --key-name designation-prod-key \
  --security-group-ids <designation-app-sg-id> \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=designation-app}]' \
  --block-device-mappings 'DeviceName=/dev/xvda,Ebs={VolumeSize=20}'

# Launch Jenkins Instance
aws ec2 run-instances \
  --image-id ami-0c55b159cbfafe1f0 \
  --instance-type t2.medium \
  --key-name designation-prod-key \
  --security-group-ids <jenkins-sg-id> \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=jenkins-server}]' \
  --block-device-mappings 'DeviceName=/dev/xvda,Ebs={VolumeSize=30}'

# Launch Monitoring Instance
aws ec2 run-instances \
  --image-id ami-0c55b159cbfafe1f0 \
  --instance-type t2.medium \
  --key-name designation-prod-key \
  --security-group-ids <monitoring-sg-id> \
  --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=monitoring-server}]' \
  --block-device-mappings 'DeviceName=/dev/xvda,Ebs={VolumeSize=20}'
```

**Note**: Replace AMI ID with latest Amazon Linux 2 or Ubuntu 22.04 AMI for your region.

### Phase 2: Ansible Infrastructure Automation

#### 2.1 Install Ansible on Your Local Machine

```bash
# Ubuntu/Debian
sudo apt update
sudo apt install -y ansible

# macOS
brew install ansible

# Windows (WSL)
sudo apt update && sudo apt install -y ansible
```

#### 2.2 Configure Ansible Inventory

The Ansible playbooks are located in `ansible/` directory. Update the inventory file with your EC2 IPs:

```bash
cd ansible/
nano inventory/hosts.yml
```

Update with your EC2 public IPs:
```yaml
all:
  children:
    application:
      hosts:
        app-server:
          ansible_host: <APP_PUBLIC_IP>
    jenkins:
      hosts:
        jenkins-server:
          ansible_host: <JENKINS_PUBLIC_IP>
    monitoring:
      hosts:
        monitoring-server:
          ansible_host: <MONITORING_PUBLIC_IP>
  vars:
    ansible_user: ec2-user
    ansible_ssh_private_key_file: ~/designation-prod-key.pem
    ansible_python_interpreter: /usr/bin/python3
```

#### 2.3 Run Ansible Playbooks

```bash
# Test connectivity
ansible all -i inventory/hosts.yml -m ping

# Setup all infrastructure
ansible-playbook -i inventory/hosts.yml playbooks/site.yml

# Or setup individually:
ansible-playbook -i inventory/hosts.yml playbooks/setup-jenkins.yml
ansible-playbook -i inventory/hosts.yml playbooks/setup-monitoring.yml
ansible-playbook -i inventory/hosts.yml playbooks/setup-application.yml
```

### Phase 3: Jenkins CI/CD Setup

#### 3.1 Access Jenkins

```bash
# Get initial admin password
ssh -i ~/designation-prod-key.pem ec2-user@<JENKINS_IP>
sudo cat /var/lib/jenkins/secrets/initialAdminPassword
```

Access Jenkins: `http://<JENKINS_IP>:8080`

#### 3.2 Install Required Plugins

Install these plugins in Jenkins:
- Docker Pipeline
- Git Plugin
- SSH Agent
- Credentials Binding
- Pipeline
- Ansible Plugin
- Trivy Plugin (or run as shell command)

#### 3.3 Configure Jenkins Credentials

Add these credentials in Jenkins:
1. **GitHub Token**: For repository access
   - ID: `github-token`
   - Type: Secret text

2. **SSH Key for Application Server**:
   - ID: `app-server-ssh`
   - Type: SSH Username with private key
   - Private key: Content of `designation-prod-key.pem`

3. **DockerHub Credentials** (if using private registry):
   - ID: `dockerhub-creds`
   - Type: Username with password

#### 3.4 Create Jenkins Pipeline

Create a new Pipeline job: "designation-service-pipeline"

Pipeline script is in: `jenkins/Jenkinsfile`

Configure:
- Repository URL: `https://github.com/Software-Mathematics/UserManagement.git`
- Branch: `*/main`
- Script Path: `designation-service-mongo/jenkins/Jenkinsfile`

### Phase 4: Application Deployment

#### 4.1 Push Code from VS Code

From your local VS Code:

```bash
# Navigate to project
cd "c:\ADK Tools\UserManagement\designation-service-mongo"

# Add all production files
git add .

# Commit changes
git commit -m "Add production deployment configurations"

# Push to GitHub
git push origin main
```

#### 4.2 Trigger Jenkins Build

Option 1: Manual trigger from Jenkins UI
Option 2: Automatic trigger on git push (configure webhook)

```bash
# Or trigger via Jenkins CLI
curl -X POST http://<JENKINS_IP>:8080/job/designation-service-pipeline/build \
  --user admin:<JENKINS_TOKEN>
```

#### 4.3 Monitor Deployment

Watch the Jenkins pipeline progress:
1. Code checkout
2. Maven build (commons-data-mongo)
3. Maven build (commons-util-mongo)
4. Maven build (designation-service-mongo)
5. Trivy security scan
6. Docker image build
7. Deploy to application server
8. Health check

### Phase 5: Monitoring Setup

#### 5.1 Access Grafana

URL: `http://<MONITORING_IP>:3000`

Default credentials:
- Username: `admin`
- Password: `admin` (change on first login)

#### 5.2 Configure Prometheus Data Source

In Grafana:
1. Configuration → Data Sources → Add data source
2. Select Prometheus
3. URL: `http://localhost:9090`
4. Save & Test

#### 5.3 Import Dashboards

Import these dashboards:
- JVM Metrics: Dashboard ID `4701`
- Spring Boot: Dashboard ID `12900`
- MongoDB: Dashboard ID `2583`
- Kafka: Dashboard ID `721`
- Node Exporter: Dashboard ID `1860`

### Phase 6: Security Scanning with Trivy

Trivy is integrated in the Jenkins pipeline and scans:
- Docker images for vulnerabilities
- Filesystem for security issues
- Dependency vulnerabilities

View Trivy reports in Jenkins build console output.

## Accessing Your Services

### Application URLs

| Service | URL | Credentials |
|---------|-----|-------------|
| Application API | http://APP_IP:6003 | None (API) |
| Swagger UI | http://APP_IP:6003/swagger-ui.html | None |
| Health Check | http://APP_IP:6003/actuator/health | None |
| JMX Metrics | http://APP_IP:5000/metrics | None |

### DevOps Tools URLs

| Service | URL | Default Credentials |
|---------|-----|---------------------|
| Jenkins | http://JENKINS_IP:8080 | admin / (from initial password) |
| Grafana | http://MONITORING_IP:3000 | admin / admin |
| Prometheus | http://MONITORING_IP:9090 | None |

## Production Operations

### Deployment Workflow

```
Developer (VS Code)
    → Push to GitHub
    → Jenkins detects change
    → Build & Test
    → Trivy Security Scan
    → Build Docker Image
    → Deploy to App Server via Ansible
    → Health Check
    → Update Monitoring
```

### Rolling Updates

To deploy new version:

```bash
# Option 1: Push code to trigger Jenkins
git push origin main

# Option 2: Manual deployment via Ansible
ansible-playbook -i ansible/inventory/hosts.yml \
  ansible/playbooks/deploy-application.yml \
  --extra-vars "version=1.0.1"
```

### Rollback Procedure

```bash
# From Jenkins server or local machine with Ansible
ssh -i ~/designation-prod-key.pem ec2-user@<APP_IP>

cd /opt/designation-service/UserManagement/designation-service-mongo

# Stop current version
docker-compose -f docker-compose.aws.yml down

# Pull previous version from git
git checkout <previous-commit-hash>

# Rebuild and start
docker-compose -f docker-compose.aws.yml build
docker-compose -f docker-compose.aws.yml up -d

# Verify
docker-compose -f docker-compose.aws.yml ps
curl http://localhost:6003/actuator/health
```

### Monitoring and Alerts

#### View Logs

```bash
# Application logs
ssh -i ~/designation-prod-key.pem ec2-user@<APP_IP>
cd /opt/designation-service/UserManagement/designation-service-mongo
docker-compose -f docker-compose.aws.yml logs -f designation-service

# System logs
tail -f /var/log/messages
```

#### Prometheus Metrics

Access Prometheus: http://MONITORING_IP:9090

Example queries:
```
# JVM Memory Usage
jvm_memory_used_bytes{application="designation-service-mongo"}

# HTTP Requests
http_server_requests_seconds_count{uri="/api/designations"}

# MongoDB Connections
mongodb_connections{state="current"}

# Kafka Consumer Lag
kafka_consumer_lag_seconds
```

#### Grafana Dashboards

Pre-configured dashboards show:
- Application health and performance
- JVM metrics (heap, GC, threads)
- MongoDB metrics (connections, operations)
- Kafka metrics (throughput, lag)
- System metrics (CPU, memory, disk)

### Backup and Disaster Recovery

#### MongoDB Backup

Automated via cron on application server:

```bash
# Manual backup
ssh -i ~/designation-prod-key.pem ec2-user@<APP_IP>
cd /opt/designation-service/UserManagement/designation-service-mongo

# Backup all databases
docker-compose -f docker-compose.aws.yml exec mongodb \
  mongodump --username admin --password admin123 \
  --authenticationDatabase admin --out /backup

# Copy to S3
docker cp mongodb:/backup ./mongodb-backup-$(date +%Y%m%d)
aws s3 cp ./mongodb-backup-$(date +%Y%m%d) \
  s3://designation-service-backups/mongodb/ --recursive
```

#### Restore from Backup

```bash
# Download from S3
aws s3 cp s3://designation-service-backups/mongodb/mongodb-backup-20250106 \
  ./mongodb-restore --recursive

# Restore to MongoDB
docker cp ./mongodb-restore mongodb:/restore
docker-compose -f docker-compose.aws.yml exec mongodb \
  mongorestore --username admin --password admin123 \
  --authenticationDatabase admin /restore
```

## Security Best Practices

### 1. Credentials Management

- ✅ Use AWS Secrets Manager for production credentials
- ✅ Rotate passwords regularly
- ✅ Use IAM roles for AWS resource access
- ✅ Never commit credentials to Git

### 2. Network Security

- ✅ Use VPC with private subnets
- ✅ Restrict security groups to minimum required
- ✅ Use Application Load Balancer with SSL
- ✅ Enable VPC Flow Logs

### 3. Application Security

- ✅ Run Trivy scans on every build
- ✅ Keep base images updated
- ✅ Use non-root user in containers
- ✅ Enable Spring Security
- ✅ Implement rate limiting

### 4. Monitoring & Logging

- ✅ Centralized logging (consider CloudWatch)
- ✅ Set up alerts for critical metrics
- ✅ Monitor security scan results
- ✅ Audit access logs

## Cost Optimization

### Monthly Cost Estimate

| Resource | Type | Monthly Cost |
|----------|------|--------------|
| Application Server | t2.small | ~$16 |
| Jenkins Server | t2.medium | ~$32 |
| Monitoring Server | t2.medium | ~$32 |
| EBS Storage (70GB) | gp3 | ~$5.60 |
| Data Transfer | 100GB | ~$9 |
| **Total** | | **~$95/month** |

### Cost Saving Tips

1. **Use Reserved Instances**: Save 30-60% for 1-3 year commitment
2. **Stop Non-Production**: Stop Jenkins/Monitoring during off-hours
3. **Use Spot Instances**: For Jenkins agents (build slaves)
4. **Optimize Storage**: Clean up old Docker images regularly
5. **Use S3 Lifecycle**: Move old backups to Glacier

## Troubleshooting

### Common Issues

**Issue: Jenkins can't connect to Application Server**
```bash
# Check security group allows Jenkins IP
# Verify SSH key is correct in Jenkins credentials
# Test SSH manually:
ssh -i ~/designation-prod-key.pem ec2-user@<APP_IP>
```

**Issue: Prometheus not scraping metrics**
```bash
# Check security group allows Monitoring IP on port 5000
# Verify JMX exporter is running:
curl http://APP_IP:5000/metrics
```

**Issue: Application won't start**
```bash
# Check memory:
free -h
# Increase swap if needed (see AWS_DEPLOYMENT.md)

# Check logs:
docker-compose -f docker-compose.aws.yml logs designation-service
```

## Maintenance

### Regular Tasks

**Weekly:**
- Review Grafana dashboards for anomalies
- Check Trivy scan results
- Review application logs

**Monthly:**
- Update system packages
- Review and optimize costs
- Backup verification test
- Security group audit

**Quarterly:**
- Update base Docker images
- Review and update monitoring alerts
- Disaster recovery drill
- Performance optimization review

## Scaling Considerations

### Horizontal Scaling

For higher load, consider:

1. **Application Load Balancer** + Multiple app instances
2. **MongoDB Replica Set** (3 nodes minimum)
3. **Kafka Cluster** (3 brokers minimum)
4. **ElastiCache** for session storage

### Migration to EKS (Future)

If you need Kubernetes later, the current Docker setup can easily migrate to EKS:
- Convert docker-compose.yml to Kubernetes manifests
- Use Helm charts for deployment
- Implement auto-scaling
- Use managed services (RDS, MSK, DocumentDB)

## Support and Documentation

### Related Documentation
- [AWS_DEPLOYMENT.md](AWS_DEPLOYMENT.md) - Basic AWS deployment
- [AWS_QUICK_START.md](AWS_QUICK_START.md) - Quick start guide
- [DOCKER_README.md](DOCKER_README.md) - Docker configuration

### Ansible Playbooks
- `ansible/playbooks/site.yml` - Complete setup
- `ansible/playbooks/setup-jenkins.yml` - Jenkins installation
- `ansible/playbooks/setup-monitoring.yml` - Monitoring setup
- `ansible/playbooks/setup-application.yml` - Application server setup
- `ansible/playbooks/deploy-application.yml` - Application deployment

### Jenkins Pipeline
- `jenkins/Jenkinsfile` - Main CI/CD pipeline
- `jenkins/scripts/` - Helper scripts

### Contact
For issues and questions: yuvraj.g@softwaremathematics.com
