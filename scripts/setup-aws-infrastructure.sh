#!/bin/bash

# AWS Infrastructure Setup Script for Designation Service
# This script automates the complete AWS infrastructure setup

set -e

echo "========================================="
echo "AWS Infrastructure Setup"
echo "Designation Service MongoDB"
echo "========================================="
echo ""

# Configuration
AWS_REGION="${AWS_REGION:-us-east-1}"
KEY_NAME="designation-prod-key"
KEY_FILE="$HOME/${KEY_NAME}.pem"

# AMI IDs (Amazon Linux 2 - update for your region)
AMI_ID="${AMI_ID:-ami-0c55b159cbfafe1f0}"

echo "Configuration:"
echo "  Region: $AWS_REGION"
echo "  Key Name: $KEY_NAME"
echo "  AMI ID: $AMI_ID"
echo ""

# Check if AWS CLI is installed
if ! command -v aws &> /dev/null; then
    echo "ERROR: AWS CLI is not installed"
    echo "Install it from: https://aws.amazon.com/cli/"
    exit 1
fi

# Check if AWS credentials are configured
if ! aws sts get-caller-identity &> /dev/null; then
    echo "ERROR: AWS credentials not configured"
    echo "Run: aws configure"
    exit 1
fi

echo "Step 1: Creating SSH Key Pair..."
if [ ! -f "$KEY_FILE" ]; then
    aws ec2 create-key-pair \
        --key-name $KEY_NAME \
        --region $AWS_REGION \
        --query 'KeyMaterial' \
        --output text > $KEY_FILE
    chmod 400 $KEY_FILE
    echo "  ✓ Key pair created: $KEY_FILE"
else
    echo "  ✓ Key pair already exists: $KEY_FILE"
fi

echo ""
echo "Step 2: Creating Security Groups..."

# Get default VPC ID
VPC_ID=$(aws ec2 describe-vpcs \
    --region $AWS_REGION \
    --filters "Name=isDefault,Values=true" \
    --query 'Vpcs[0].VpcId' \
    --output text)

echo "  Using VPC: $VPC_ID"

# Create Security Group for Application Server
APP_SG_ID=$(aws ec2 create-security-group \
    --group-name designation-app-sg \
    --description "Security group for designation service application" \
    --vpc-id $VPC_ID \
    --region $AWS_REGION \
    --query 'GroupId' \
    --output text 2>/dev/null || \
    aws ec2 describe-security-groups \
        --region $AWS_REGION \
        --filters "Name=group-name,Values=designation-app-sg" \
        --query 'SecurityGroups[0].GroupId' \
        --output text)

echo "  Application SG: $APP_SG_ID"

# Add inbound rules for application server
aws ec2 authorize-security-group-ingress \
    --group-id $APP_SG_ID \
    --region $AWS_REGION \
    --protocol tcp --port 22 --cidr 0.0.0.0/0 2>/dev/null || true
aws ec2 authorize-security-group-ingress \
    --group-id $APP_SG_ID \
    --region $AWS_REGION \
    --protocol tcp --port 6003 --cidr 0.0.0.0/0 2>/dev/null || true
aws ec2 authorize-security-group-ingress \
    --group-id $APP_SG_ID \
    --region $AWS_REGION \
    --protocol tcp --port 5000 --cidr 0.0.0.0/0 2>/dev/null || true
aws ec2 authorize-security-group-ingress \
    --group-id $APP_SG_ID \
    --region $AWS_REGION \
    --protocol tcp --port 9100 --cidr 0.0.0.0/0 2>/dev/null || true

# Create Security Group for Jenkins Server
JENKINS_SG_ID=$(aws ec2 create-security-group \
    --group-name designation-jenkins-sg \
    --description "Security group for Jenkins CI/CD server" \
    --vpc-id $VPC_ID \
    --region $AWS_REGION \
    --query 'GroupId' \
    --output text 2>/dev/null || \
    aws ec2 describe-security-groups \
        --region $AWS_REGION \
        --filters "Name=group-name,Values=designation-jenkins-sg" \
        --query 'SecurityGroups[0].GroupId' \
        --output text)

echo "  Jenkins SG: $JENKINS_SG_ID"

aws ec2 authorize-security-group-ingress \
    --group-id $JENKINS_SG_ID \
    --region $AWS_REGION \
    --protocol tcp --port 22 --cidr 0.0.0.0/0 2>/dev/null || true
aws ec2 authorize-security-group-ingress \
    --group-id $JENKINS_SG_ID \
    --region $AWS_REGION \
    --protocol tcp --port 8080 --cidr 0.0.0.0/0 2>/dev/null || true

# Create Security Group for Monitoring Server
MONITORING_SG_ID=$(aws ec2 create-security-group \
    --group-name designation-monitoring-sg \
    --description "Security group for monitoring server" \
    --vpc-id $VPC_ID \
    --region $AWS_REGION \
    --query 'GroupId' \
    --output text 2>/dev/null || \
    aws ec2 describe-security-groups \
        --region $AWS_REGION \
        --filters "Name=group-name,Values=designation-monitoring-sg" \
        --query 'SecurityGroups[0].GroupId' \
        --output text)

echo "  Monitoring SG: $MONITORING_SG_ID"

aws ec2 authorize-security-group-ingress \
    --group-id $MONITORING_SG_ID \
    --region $AWS_REGION \
    --protocol tcp --port 22 --cidr 0.0.0.0/0 2>/dev/null || true
aws ec2 authorize-security-group-ingress \
    --group-id $MONITORING_SG_ID \
    --region $AWS_REGION \
    --protocol tcp --port 3000 --cidr 0.0.0.0/0 2>/dev/null || true
aws ec2 authorize-security-group-ingress \
    --group-id $MONITORING_SG_ID \
    --region $AWS_REGION \
    --protocol tcp --port 9090 --cidr 0.0.0.0/0 2>/dev/null || true
aws ec2 authorize-security-group-ingress \
    --group-id $MONITORING_SG_ID \
    --region $AWS_REGION \
    --protocol tcp --port 9100 --cidr 0.0.0.0/0 2>/dev/null || true

echo ""
echo "Step 3: Launching EC2 Instances..."

# Launch Application Server
echo "  Launching Application Server (t2.small)..."
APP_INSTANCE_ID=$(aws ec2 run-instances \
    --image-id $AMI_ID \
    --instance-type t2.small \
    --key-name $KEY_NAME \
    --security-group-ids $APP_SG_ID \
    --region $AWS_REGION \
    --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=designation-app},{Key=Role,Value=application}]' \
    --block-device-mappings 'DeviceName=/dev/xvda,Ebs={VolumeSize=20,VolumeType=gp3}' \
    --query 'Instances[0].InstanceId' \
    --output text)

echo "    Instance ID: $APP_INSTANCE_ID"

# Launch Jenkins Server
echo "  Launching Jenkins Server (t2.medium)..."
JENKINS_INSTANCE_ID=$(aws ec2 run-instances \
    --image-id $AMI_ID \
    --instance-type t2.medium \
    --key-name $KEY_NAME \
    --security-group-ids $JENKINS_SG_ID \
    --region $AWS_REGION \
    --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=jenkins-server},{Key=Role,Value=jenkins}]' \
    --block-device-mappings 'DeviceName=/dev/xvda,Ebs={VolumeSize=30,VolumeType=gp3}' \
    --query 'Instances[0].InstanceId' \
    --output text)

echo "    Instance ID: $JENKINS_INSTANCE_ID"

# Launch Monitoring Server
echo "  Launching Monitoring Server (t2.medium)..."
MONITORING_INSTANCE_ID=$(aws ec2 run-instances \
    --image-id $AMI_ID \
    --instance-type t2.medium \
    --key-name $KEY_NAME \
    --security-group-ids $MONITORING_SG_ID \
    --region $AWS_REGION \
    --tag-specifications 'ResourceType=instance,Tags=[{Key=Name,Value=monitoring-server},{Key=Role,Value=monitoring}]' \
    --block-device-mappings 'DeviceName=/dev/xvda,Ebs={VolumeSize=20,VolumeType=gp3}' \
    --query 'Instances[0].InstanceId' \
    --output text)

echo "    Instance ID: $MONITORING_INSTANCE_ID"

echo ""
echo "Step 4: Waiting for instances to be running..."
aws ec2 wait instance-running --instance-ids $APP_INSTANCE_ID $JENKINS_INSTANCE_ID $MONITORING_INSTANCE_ID --region $AWS_REGION
echo "  ✓ All instances are running"

echo ""
echo "Step 5: Getting instance details..."

APP_IP=$(aws ec2 describe-instances \
    --instance-ids $APP_INSTANCE_ID \
    --region $AWS_REGION \
    --query 'Reservations[0].Instances[0].PublicIpAddress' \
    --output text)

JENKINS_IP=$(aws ec2 describe-instances \
    --instance-ids $JENKINS_INSTANCE_ID \
    --region $AWS_REGION \
    --query 'Reservations[0].Instances[0].PublicIpAddress' \
    --output text)

MONITORING_IP=$(aws ec2 describe-instances \
    --instance-ids $MONITORING_INSTANCE_ID \
    --region $AWS_REGION \
    --query 'Reservations[0].Instances[0].PublicIpAddress' \
    --output text)

echo ""
echo "========================================="
echo "Infrastructure Setup Complete!"
echo "========================================="
echo ""
echo "Instance Details:"
echo "-----------------"
echo "Application Server:"
echo "  Instance ID: $APP_INSTANCE_ID"
echo "  Public IP:   $APP_IP"
echo "  SSH:         ssh -i $KEY_FILE ec2-user@$APP_IP"
echo ""
echo "Jenkins Server:"
echo "  Instance ID: $JENKINS_INSTANCE_ID"
echo "  Public IP:   $JENKINS_IP"
echo "  SSH:         ssh -i $KEY_FILE ec2-user@$JENKINS_IP"
echo "  Jenkins URL: http://$JENKINS_IP:8080"
echo ""
echo "Monitoring Server:"
echo "  Instance ID: $MONITORING_INSTANCE_ID"
echo "  Public IP:   $MONITORING_IP"
echo "  SSH:         ssh -i $KEY_FILE ec2-user@$MONITORING_IP"
echo "  Grafana URL: http://$MONITORING_IP:3000"
echo "  Prometheus:  http://$MONITORING_IP:9090"
echo ""
echo "========================================="
echo "Next Steps:"
echo "========================================="
echo ""
echo "1. Update Ansible inventory file:"
echo "   ansible/inventory/hosts.yml"
echo ""
echo "2. Replace the IP addresses:"
echo "   APP_SERVER_PUBLIC_IP:        $APP_IP"
echo "   JENKINS_SERVER_PUBLIC_IP:    $JENKINS_IP"
echo "   MONITORING_SERVER_PUBLIC_IP: $MONITORING_IP"
echo ""
echo "3. Run Ansible to setup all servers:"
echo "   cd ansible/"
echo "   ansible-playbook -i inventory/hosts.yml playbooks/site.yml"
echo ""
echo "4. Access Jenkins and complete setup"
echo ""
echo "Estimated monthly cost: ~\$90-100"
echo ""
echo "To terminate all resources, run:"
echo "  aws ec2 terminate-instances --instance-ids $APP_INSTANCE_ID $JENKINS_INSTANCE_ID $MONITORING_INSTANCE_ID --region $AWS_REGION"
echo ""
