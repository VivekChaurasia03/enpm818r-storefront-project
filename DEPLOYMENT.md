# Complete Storefront Infrastructure and Application Deployment Guide

## Overview
This guide provides end-to-end deployment instructions for the Storefront application on AWS infrastructure using CloudFormation, EKS, and automated deployment scripts.

## Architecture Overview

![AWS Infrastructure Dependency Graph](storefront/image.png)

The infrastructure consists of:
- **VPC**: Core networking infrastructure
- **Database**: RDS MySQL with credentials stored in AWS Secrets Manager
- **ECR Repositories**: Container image storage for microservices
- **EKS Cluster**: Kubernetes cluster for application orchestration
- **Bastion Host**: Secure access for database initialization and container deployment
- **External Secrets**: Integration between AWS Secrets Manager and Kubernetes

## Prerequisites

### AWS Configuration Verification
Before starting deployment, verify your AWS setup:

```bash
# 1. Verify AWS CLI is configured
aws sts get-caller-identity

# 2. Check AWS region configuration
aws configure get region

# 3. Verify you have necessary permissions for:
#    - CloudFormation stack creation/deletion
#    - EKS cluster management
#    - RDS instance creation
#    - ECR repository management
#    - IAM role creation
#    - Secrets Manager access
```

### Required Tools
- AWS CLI (v2.x)
- kubectl
- Docker
- Helm (for External Secrets Operator)

## Phase 1: Infrastructure Deployment

### Step 1: Deploy Core Infrastructure
Deploy CloudFormation stacks in dependency order:

```bash
# 1. VPC (base networking)
aws cloudformation deploy \
  --stack-name storefront-vpc \
  --template-file infrastructure/vpc.yml \
  --capabilities CAPABILITY_IAM

# 2. ECR Repositories (for container images)
aws cloudformation deploy \
  --stack-name storefront-ecr \
  --template-file infrastructure/ecr-repos.yml \
  --capabilities CAPABILITY_IAM

# 3. Database (RDS MySQL)
aws cloudformation deploy \
  --stack-name storefront-db \
  --template-file infrastructure/db.yml \
  --capabilities CAPABILITY_IAM

# 4. Bastion Host (for secure access)
aws cloudformation deploy \
  --stack-name storefront-bastion \
  --template-file infrastructure/bastion.yml \
  --capabilities CAPABILITY_IAM

# 5. EKS Cluster
aws cloudformation deploy \
  --stack-name storefront-eks \
  --template-file infrastructure/eks-cluster.yml \
  --capabilities CAPABILITY_IAM

# 6. EKS Node Groups
aws cloudformation deploy \
  --stack-name storefront-nodegroup \
  --template-file infrastructure/eks-nodegroups.yml \
  --capabilities CAPABILITY_IAM

# 7. EKS Add-ons (ALB Controller, etc.)
aws cloudformation deploy \
  --stack-name storefront-addons \
  --template-file infrastructure/eks-addons.yml \
  --capabilities CAPABILITY_IAM

# 8. External Secrets IAM (for secure secret management)
aws cloudformation deploy \
  --stack-name storefront-external-secrets-iam \
  --template-file infrastructure/external-secrets-iam.yml \
  --capabilities CAPABILITY_NAMED_IAM
```

### Step 2: Monitor Stack Deployment
Some stacks take 10-20 minutes to deploy. Monitor progress:

```bash
# Check stack status
aws cloudformation describe-stacks \
  --stack-name <stack-name> \
  --query 'Stacks[0].StackStatus' \
  --output text

# Monitor all stacks
aws cloudformation list-stacks \
  --query 'StackSummaries[?StackStatus!=`DELETE_COMPLETE`].{StackName:StackName, Status:StackStatus, Updated:LastUpdatedTime}' \
  --output table
```

Wait for all stacks to show `CREATE_COMPLETE` status before proceeding.

## Phase 2: Database Initialization

### Step 1: Connect to Bastion Host

```bash
# Get bastion instance ID
INSTANCE_ID=$(aws cloudformation describe-stacks \
  --stack-name storefront-bastion \
  --query "Stacks[0].Outputs[?OutputKey=='BastionInstanceId'].OutputValue" \
  --output text)

# Connect via AWS Systems Manager
aws ssm start-session --target $INSTANCE_ID
```

### Step 2: Initialize Database

Once connected to the bastion host:

```bash
# Run the database initialization script
initialize-db
```

This script:
- Retrieves database credentials from AWS Secrets Manager
- Connects to the RDS instance
- Creates the database schema
- Seeds initial data

### Step 3: Deploy Initial Container Images

While still on the bastion host:

```bash
# Deploy initial container images to ECR
deploy-images
```

This script:
- Builds all microservice images
- Tags them appropriately
- Pushes to ECR repositories

## Phase 3: Kubernetes Application Deployment

### Step 1: Configure Local Environment

```bash
# Update kubectl configuration for the EKS cluster
CLUSTER_NAME=$(aws ssm get-parameter \
  --name /storefront/eks-cluster-name \
  --query 'Parameter.Value' \
  --output text)

aws eks update-kubeconfig --name $CLUSTER_NAME --region $(aws configure get region)

# Verify cluster access
kubectl get nodes
```

### Step 2: Setup External Secrets Operator

```bash
# Run the external secrets setup script
chmod +x scripts/setup-external-secrets.sh
./scripts/setup-external-secrets.sh
```

This script:
- Installs External Secrets Operator via Helm
- Creates IAM role with IRSA for AWS Secrets Manager access
- Deploys SecretStore and ExternalSecret configurations
- Automatically syncs database credentials from AWS Secrets Manager

### Step 3: Build and Push Application Images

```bash
# Build and push all container images
chmod +x scripts/build-and-push.sh
./scripts/build-and-push.sh
```

### Step 4: Update Kubernetes Manifests

```bash
# Update deployment manifests with real ECR URIs
chmod +x scripts/update-manifests.sh
./scripts/update-manifests.sh
```

### Step 5: Deploy Application to EKS

**Option A: Automated Deployment (Recommended)**
```bash
# Complete automated deployment
chmod +x scripts/deploy-to-eks.sh
./scripts/deploy-to-eks.sh
```

**Option B: Manual Step-by-Step Deployment**
```bash
# 1. Deploy external secrets configuration
kubectl apply -f storefront/k8s/external-secrets.yaml

# 2. Verify secrets are created
kubectl get externalsecrets
kubectl get secrets db-credentials

# 3. Deploy services (for service discovery)
kubectl apply -f storefront/k8s/services.yaml

# 4. Deploy applications
kubectl apply -f storefront/k8s/deployments.yaml

# 5. Wait for deployments to be ready
kubectl wait --for=condition=available --timeout=300s deployment/frontend-deployment
kubectl wait --for=condition=available --timeout=300s deployment/inventory-deployment
kubectl wait --for=condition=available --timeout=300s deployment/orders-deployment
kubectl wait --for=condition=available --timeout=300s deployment/delivery-deployment

# 6. Deploy ingress (external access)
kubectl apply -f storefront/k8s/ingress.yaml
```

### Step 6: Verify Deployment

```bash
# Check all resources
kubectl get deployments
kubectl get services
kubectl get ingress
kubectl get externalsecrets

# Get ALB URL
ALB_URL=$(kubectl get ingress storefront-ingress -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
echo "Application URL: http://$ALB_URL"
```

## Application Architecture

### Service Discovery
The application uses nginx proxy for service discovery, which works identically in both Docker Compose and Kubernetes:

```nginx
location /api/inventory/ {
    proxy_pass http://inventory-service/api/;
}
location /api/orders/ {
    proxy_pass http://orders-service/api/;
}
location /api/delivery/ {
    proxy_pass http://delivery-service/api/;
}
```

### Database Connection
- **Local Development**: `mysql+pymysql://root:root@mysql:3306/storefront_db`
- **Production (EKS)**: Database URL automatically constructed from AWS Secrets Manager credentials

### Security Features
- **No hardcoded credentials**: All secrets managed via AWS Secrets Manager
- **IRSA (IAM Roles for Service Accounts)**: Secure AWS API access
- **Private subnets**: Database and internal services not directly accessible
- **ALB**: Load balancer with health checks and SSL termination capability

## Monitoring and Troubleshooting

### Check Pod Status
```bash
kubectl get pods
kubectl describe pod <pod-name>
kubectl logs <pod-name>
```

### Verify Service Discovery
```bash
kubectl exec -it <frontend-pod> -- nslookup inventory-service
kubectl exec -it <frontend-pod> -- curl http://inventory-service/api/health
```

### Database Connection Issues
```bash
kubectl logs -l app=inventory | grep -i database
kubectl logs -l app=orders | grep -i database
kubectl logs -l app=delivery | grep -i database
```

### External Secrets Troubleshooting
```bash
kubectl get externalsecrets
kubectl describe externalsecret db-credentials-external
kubectl logs -n external-secrets-system -l app.kubernetes.io/name=external-secrets
```

### Scaling Services
```bash
kubectl scale deployment inventory-deployment --replicas=3
kubectl scale deployment orders-deployment --replicas=3
```

## Cleanup

### Delete Application
```bash
kubectl delete -f storefront/k8s/
```

### Delete Infrastructure Stacks
```bash
# Delete in reverse order to avoid dependency issues
aws cloudformation delete-stack --stack-name storefront-external-secrets-iam
aws cloudformation delete-stack --stack-name storefront-addons
aws cloudformation delete-stack --stack-name storefront-nodegroup
aws cloudformation delete-stack --stack-name storefront-eks
aws cloudformation delete-stack --stack-name storefront-bastion
aws cloudformation delete-stack --stack-name storefront-db
aws cloudformation delete-stack --stack-name storefront-ecr
aws cloudformation delete-stack --stack-name storefront-vpc
```

### Monitor Deletion
```bash
aws cloudformation describe-stacks \
  --stack-name <stack-name> \
  --query 'Stacks[0].StackStatus' \
  --output text
```

## Cost Considerations

**High-cost resources that should be deleted when not in use:**
- EKS Cluster ($0.10/hour)
- RDS Database ($0.017-0.34/hour depending on instance type)
- Bastion Host ($0.0116/hour for t3.micro)
- ALB ($0.0225/hour + data processing)

**Low-cost resources safe to keep:**
- VPC, Security Groups, IAM Roles (free)
- ECR repositories (storage costs only)
- CloudWatch logs (minimal costs)

## Production Considerations

### Security Enhancements
- Enable AWS Config for compliance monitoring
- Set up AWS GuardDuty for threat detection
- Implement AWS WAF for web application firewall
- Enable VPC Flow Logs for network monitoring

### Monitoring and Observability
- Deploy Prometheus and Grafana for metrics
- Set up AWS X-Ray for distributed tracing
- Configure CloudWatch dashboards
- Implement application health checks

### High Availability
- Configure Horizontal Pod Autoscaler (HPA)
- Set up Vertical Pod Autoscaler (VPA)
- Implement cluster autoscaler
- Configure multi-AZ RDS deployment

### CI/CD Integration
- Set up GitHub Actions for automated deployments
- Implement blue-green deployment strategy
- Configure automated testing pipelines
- Set up container vulnerability scanning

## Support Information

### Key Infrastructure Details
- **VPC CIDR**: Configured for multi-AZ deployment
- **Database**: MySQL 8.0 with automated backups
- **EKS**: Kubernetes 1.27+ with managed node groups
- **Container Registry**: Private ECR repositories
- **Secret Management**: AWS Secrets Manager with External Secrets Operator

### Service Ports
- Frontend: 80 (nginx)
- Inventory Service: 5000
- Orders Service: 5000  
- Delivery Service: 5000
- Database: 3306

This deployment guide provides a complete, production-ready setup for the Storefront application on AWS infrastructure.