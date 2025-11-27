# Complete Storefront Deployment Guide

## Overview
This comprehensive guide provides end-to-end deployment instructions for the Storefront application on AWS using CloudFormation and EKS. All issues from previous deployments have been fixed in this guide.

## Architecture
- **VPC**: Multi-AZ networking with public and private subnets
- **RDS MySQL**: Database with credentials in AWS Secrets Manager
- **ECR**: Container registries for all microservices
- **EKS Cluster**: Kubernetes 1.29 with 2 t3.small node groups
- **Bastion Host**: EC2 instance with kubectl, Helm, and deployment tools pre-installed
- **External Secrets Operator**: Syncs AWS Secrets Manager to Kubernetes secrets

## Prerequisites

### Local Machine Requirements
```bash
# 1. AWS CLI v2
aws --version

# 2. AWS credentials configured
aws configure
aws sts get-caller-identity

# 3. Session Manager plugin (for bastion access)
# Windows: Download from https://docs.aws.amazon.com/systems-manager/latest/userguide/session-manager-working-with-install-plugin.html
# Mac: brew install --cask session-manager-plugin
# Linux: See AWS documentation

# 4. Verify AWS region
aws configure get region  # Should be us-east-1 or your preferred region
```

### Required AWS Permissions
Your IAM user/role needs permissions for:
- CloudFormation (create/update/delete stacks)
- VPC, EC2, RDS, EKS, ECR
- IAM (create roles and policies)
- Secrets Manager
- Systems Manager (SSM)

---

## Phase 1: Infrastructure Deployment

### Option A: Automated Deployment (Recommended)

Use the automated script that handles all dependencies and correct IAM capabilities:

```bash
# Clone the repository (if not already done)
git clone <repository-url>
cd enpm818r-storefront-project

# Make the script executable
chmod +x scripts/deploy-infrastructure.sh

# Run the deployment script
./scripts/deploy-infrastructure.sh
```

This script will deploy all stacks in order:
1. VPC
2. ECR Repositories
3. Database (RDS MySQL)
4. Bastion Host (with kubectl and Helm pre-installed)
5. EKS Cluster
6. EKS Node Groups (2x t3.small instances)
7. External Secrets IAM Role

**Deployment time**: ~20-25 minutes total

### Option B: Manual Step-by-Step Deployment

If you prefer manual control, deploy stacks individually:

```bash
# 1. VPC
aws cloudformation deploy \
  --stack-name storefront-vpc \
  --template-file infrastructure/vpc.yml \
  --capabilities CAPABILITY_IAM

# 2. ECR Repositories
aws cloudformation deploy \
  --stack-name storefront-ecr \
  --template-file infrastructure/ecr-repos.yml \
  --capabilities CAPABILITY_IAM

# 3. Database
aws cloudformation deploy \
  --stack-name storefront-db \
  --template-file infrastructure/db.yml \
  --capabilities CAPABILITY_IAM

# 4. Bastion Host (NOTE: CAPABILITY_NAMED_IAM required)
aws cloudformation deploy \
  --stack-name storefront-bastion \
  --template-file infrastructure/bastion.yml \
  --capabilities CAPABILITY_NAMED_IAM

# 5. EKS Cluster (NOTE: CAPABILITY_NAMED_IAM required)
aws cloudformation deploy \
  --stack-name storefront-eks \
  --template-file infrastructure/eks-cluster.yml \
  --capabilities CAPABILITY_NAMED_IAM

# 6. EKS Node Groups
aws cloudformation deploy \
  --stack-name storefront-nodegroup \
  --template-file infrastructure/eks-nodegroups.yml \
  --capabilities CAPABILITY_IAM

# 7. External Secrets IAM (requires OIDC provider from EKS)
# Get required parameters first
CLUSTER_NAME=$(aws ssm get-parameter --name /storefront/eks-cluster-name --query 'Parameter.Value' --output text)
OIDC_URL=$(aws eks describe-cluster --name $CLUSTER_NAME --query 'cluster.identity.oidc.issuer' --output text)
AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
OIDC_ARN="arn:aws:iam::${AWS_ACCOUNT_ID}:oidc-provider/${OIDC_URL#https://}"

aws cloudformation deploy \
  --stack-name storefront-external-secrets-iam \
  --template-file infrastructure/external-secrets-iam.yml \
  --parameter-overrides \
      EKSClusterName=$CLUSTER_NAME \
      OIDCProviderArn=$OIDC_ARN \
  --capabilities CAPABILITY_NAMED_IAM
```

### Monitor Stack Deployment

```bash
# Check individual stack status
aws cloudformation describe-stacks \
  --stack-name storefront-eks \
  --query 'Stacks[0].StackStatus' \
  --output text

# Monitor all stacks
aws cloudformation list-stacks \
  --query 'StackSummaries[?StackStatus!=`DELETE_COMPLETE`].[StackName,StackStatus]' \
  --output table
```

---

## Phase 2: Application Deployment on Bastion

### Step 1: Connect to Bastion

```bash
# Get bastion instance ID
INSTANCE_ID=$(aws cloudformation describe-stacks \
  --stack-name storefront-bastion \
  --query "Stacks[0].Outputs[?OutputKey=='BastionInstanceId'].OutputValue" \
  --output text)

echo "Connecting to bastion instance: $INSTANCE_ID"

# Connect via AWS Systems Manager
aws ssm start-session --target $INSTANCE_ID
```

**Note**: Bastion now has kubectl and Helm pre-installed via UserData.

### Step 2: Verify Tools and Update kubeconfig

```bash
# Verify kubectl and helm are installed
kubectl version --client
helm version

# Navigate to project directory
cd /opt/enpm818r-storefront-project

# Pull latest code (if any updates)
git pull

# Configure kubectl for EKS cluster
CLUSTER_NAME=$(aws ssm get-parameter --name /storefront/eks-cluster-name --query 'Parameter.Value' --output text)
aws eks update-kubeconfig --name $CLUSTER_NAME --region us-east-1

# Verify cluster access
kubectl get nodes
# Expected: 2 nodes in Ready status (t3.small instances)
```

### Step 3: Build and Push Docker Images

```bash
# Build and push all container images to ECR
chmod +x scripts/build-and-push.sh
./scripts/build-and-push.sh
```

**What this does**:
- Logs into ECR
- Builds Docker images for: frontend, inventory, orders, delivery services
- Pushes images to ECR repositories
- Takes ~10-15 minutes

### Step 4: Setup External Secrets Operator

```bash
# Install External Secrets Operator and configure secrets
chmod +x scripts/setup-external-secrets.sh
./scripts/setup-external-secrets.sh
```

**What this script does** (now fully automated):
- Installs External Secrets Operator via Helm
- Configures IAM role for service account (IRSA)
- Deploys SecretStore and ExternalSecret resources
- **Automatically creates db-credentials secret** (from Secrets Manager or manually if sync fails)
- **Automatically creates email-credentials secret** (with dummy values - update later for real email)
- No manual intervention needed!

**Verify secrets**:
```bash
kubectl get secrets
# Should show:
# - db-credentials
# - email-credentials
```

### Step 5: Update Kubernetes Manifests

```bash
# Update deployments.yaml with real ECR URIs
chmod +x scripts/update-manifests.sh
./scripts/update-manifests.sh
```

### Step 6: Deploy Application

```bash
# Deploy Kubernetes services (for service discovery)
kubectl apply -f storefront/k8s/services.yaml

# Deploy application deployments
kubectl apply -f storefront/k8s/deployments.yaml

# Check pod status
kubectl get pods -w
```

**Expected result**:
- All 4 deployments running with 1/1 replicas
- All pods in "Running" status
- Readiness probes passing (health checks at `/api/`)

**Note**: Health checks use `/api/` endpoint (not `/api/health`) which is correct for these services.

### Step 7: Expose Frontend via LoadBalancer

```bash
# Change frontend service to LoadBalancer type
kubectl patch service frontend-service -p '{"spec":{"type":"LoadBalancer"}}'

# Wait for Load Balancer to be provisioned (~2-3 minutes)
kubectl get service frontend-service -w

# Get the Load Balancer URL
LB_URL=$(kubectl get service frontend-service -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
echo "Application URL: http://$LB_URL"
```

### Step 8: Test the Application

```bash
# Test from bastion
curl http://$LB_URL/

# Test inventory API
curl http://$LB_URL/api/inventory/products

# Test orders API
curl http://$LB_URL/api/orders/

# Test delivery API
curl http://$LB_URL/api/delivery/
```

**From your local browser**:
1. Copy the Load Balancer URL
2. Wait 5-10 minutes for DNS propagation
3. Open in browser: `http://<your-lb-url>`
4. You should see the storefront application

---

## Verification and Troubleshooting

### Check All Resources

```bash
# Check pods
kubectl get pods
# All should be Running with 1/1 ready

# Check services
kubectl get services
# frontend-service should have EXTERNAL-IP (LoadBalancer DNS)

# Check deployments
kubectl get deployments
# All should show 1/1 READY

# Check secrets
kubectl get secrets
# Should have db-credentials and email-credentials
```

### View Logs

```bash
# View logs for a specific service
kubectl logs -l app=frontend --tail=50
kubectl logs -l app=inventory --tail=50
kubectl logs -l app=orders --tail=50
kubectl logs -l app=delivery --tail=50

# Follow logs in real-time
kubectl logs -f deployment/frontend-deployment
```

### Common Issues and Solutions

#### Issue: Pods stuck in Pending
```bash
# Check node capacity
kubectl describe nodes

# Check pod events
kubectl get events --sort-by='.lastTimestamp'

# Solution: Nodes upgraded to t3.small, should support 11 pods each
```

#### Issue: ImagePullBackOff
```bash
# Verify ECR images exist
aws ecr describe-images --repository-name storefront-frontend

# Solution: Run build-and-push.sh script
```

#### Issue: CrashLoopBackOff
```bash
# Check pod logs
kubectl logs <pod-name>

# Common cause: Database connection issues
# Verify db-credentials secret exists
kubectl get secret db-credentials -o yaml
```

#### Issue: Secrets not syncing
```bash
# Check External Secrets Operator logs
kubectl logs -n external-secrets-system -l app.kubernetes.io/name=external-secrets

# Check ExternalSecret status
kubectl describe externalsecret db-credentials-external

# Solution: Script now creates secrets manually if External Secrets fails
```

---

## Scaling and Performance

### Scale Deployments

```bash
# Scale individual service
kubectl scale deployment inventory-deployment --replicas=2

# Scale all services
kubectl scale deployment --all --replicas=2

# Verify scaling
kubectl get pods
```

**Note**: With t3.small nodes (11 pods each x 2 nodes = 22 total capacity), you can run:
- 2 replicas of each service = 8 application pods
- Plus system pods (~6-8)
- Total: ~14-16 pods (fits comfortably)

### Resource Limits

Current configuration (per pod):
- **Requests**: 250m CPU, 256Mi memory
- **Limits**: 500m CPU, 512Mi memory

These are appropriate for t3.small instances (2 vCPU, 2GB RAM).

---

## Updating Email Credentials (Optional)

To enable email functionality for order confirmations:

```bash
# Delete dummy email credentials
kubectl delete secret email-credentials

# Create with real Gmail App Password
kubectl create secret generic email-credentials \
  --from-literal=username='your-email@gmail.com' \
  --from-literal=password='your-gmail-app-password' \
  --from-literal=from-email='your-email@gmail.com'

# Restart orders service to pick up new credentials
kubectl rollout restart deployment/orders-deployment
```

**Getting Gmail App Password**:
1. Enable 2-factor authentication on your Gmail account
2. Go to https://myaccount.google.com/apppasswords
3. Create an app password for "Mail"
4. Use that password (not your regular Gmail password)

---

## Cleanup

### Delete Application Only

```bash
# Delete Kubernetes resources
kubectl delete -f storefront/k8s/deployments.yaml
kubectl delete -f storefront/k8s/services.yaml
```

### Delete All Infrastructure

```bash
# Delete in reverse order
aws cloudformation delete-stack --stack-name storefront-external-secrets-iam
aws cloudformation delete-stack --stack-name storefront-nodegroup
aws cloudformation delete-stack --stack-name storefront-eks
aws cloudformation delete-stack --stack-name storefront-bastion
aws cloudformation delete-stack --stack-name storefront-db
aws cloudformation delete-stack --stack-name storefront-ecr
aws cloudformation delete-stack --stack-name storefront-vpc

# Monitor deletion
aws cloudformation list-stacks --stack-status-filter DELETE_IN_PROGRESS
```

---

## Cost Estimation

**Hourly costs** (us-east-1 region):
- EKS Cluster: $0.10/hour
- 2x t3.small instances: ~$0.04/hour
- RDS db.t3.micro: ~$0.017/hour
- Bastion t3.micro: ~$0.012/hour
- Classic Load Balancer: ~$0.025/hour + data transfer
- **Total**: ~$0.20/hour (~$5/day if running 24/7)

**To minimize costs**:
- Delete nodegroup and EKS cluster when not in use
- Keep VPC, ECR (minimal/no cost)
- Keep database if you need to preserve data

---

## Key Differences from Previous Deployment

### ✅ Fixed Issues

1. **Bastion kubectl/Helm**: Now pre-installed via UserData
2. **Health checks**: Changed from `/api/health` to `/api/` (correct endpoint)
3. **Node capacity**: Upgraded from t3.micro to t3.small (11 pods vs 4 pods per node)
4. **Replica count**: Changed from 2 to 1 replica per deployment
5. **Secret creation**: Now fully automated with fallback to manual creation
6. **Email credentials**: Automatically created with dummy values
7. **IAM capabilities**: Fixed CAPABILITY_NAMED_IAM for bastion and EKS stacks
8. **External Secrets**: Better error handling and automatic fallback

### 📁 File Modifications

- **bastion.yml**: Added kubectl and Helm installation in UserData
- **eks-nodegroups.yml**: Changed from t3.micro to t3.small
- **deployments.yaml**: Changed replicas from 2 to 1, health checks to `/api/`
- **setup-external-secrets.sh**: Added automatic secret creation with fallbacks
- **deploy-infrastructure.sh**: New automated deployment script

---

## Architecture Diagram

```
                                    Internet
                                       |
                                       v
                              [Load Balancer]
                                       |
           +---------------------------+---------------------------+
           |                                                       |
    [Frontend Pod]                                         [Frontend Pod]
           |                                                       |
           +---------------------------+---------------------------+
                                       |
                              [Nginx Reverse Proxy]
                                       |
           +---------------------------+---------------------------+
           |                           |                           |
   [Inventory Pod]              [Orders Pod]              [Delivery Pod]
           |                           |                           |
           +---------------------------+---------------------------+
                                       |
                              [RDS MySQL Database]
                              (storefront_db)
```

**Service Discovery**: All services use Kubernetes DNS (e.g., `http://inventory-service/api/`)

---

## Support and Additional Resources

- **AWS EKS Documentation**: https://docs.aws.amazon.com/eks/
- **External Secrets Operator**: https://external-secrets.io/
- **kubectl Cheat Sheet**: https://kubernetes.io/docs/reference/kubectl/cheatsheet/

For issues or questions, check the Troubleshooting section above or review pod logs.

---

## Summary

This deployment guide reflects all lessons learned from the initial deployment. All known issues have been fixed:

✅ kubectl and Helm pre-installed on bastion
✅ Correct health check endpoints
✅ Sufficient node capacity (t3.small)
✅ Correct IAM capabilities in all stacks
✅ Automated secret creation with fallbacks
✅ Deployment scripts with proper dependencies
✅ LoadBalancer for frontend access

The deployment should now complete smoothly without manual intervention.
