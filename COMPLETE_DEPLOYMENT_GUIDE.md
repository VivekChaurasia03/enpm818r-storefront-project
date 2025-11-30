# Complete Storefront Deployment Guide

## Overview
This comprehensive guide provides end-to-end deployment instructions for the Storefront application on AWS using CloudFormation and EKS. All issues from previous deployments have been fixed in this guide.

## Architecture
- **VPC**: Multi-AZ networking with public and private subnets
- **RDS MySQL**: Database with credentials in AWS Secrets Manager
- **ECR**: Container registries for all microservices
- **EKS Cluster**: Kubernetes 1.29 with 2 t3.small node groups
- **Bastion Host**: EC2 instance with kubectl, Helm, and deployment tools pre-installed
- **LoadBalancer**: AWS Classic Load Balancer for frontend access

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

Deploy stacks individually in the correct order:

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

```

**Deployment time**: ~20-25 minutes total

**Note**: The SSM parameter `/storefront/eks-cluster-name` is now automatically created by the eks-cluster.yml stack.

### Configure EKS Cluster Access

After infrastructure deployment, you need to grant EKS access to your IAM user and the bastion role:

**Option 1: Using AWS Console (Recommended)**

1. Go to AWS Console → EKS → Clusters → storefront-eks-cluster
2. Click the **"Access"** tab
3. Click **"Create access entry"**

**For your IAM user:**
- Principal ARN: `arn:aws:iam::<your-account-id>:user/<your-username>`
- Click "Next"
- Select access policy: **AmazonEKSClusterAdminPolicy**
- Access scope: **Cluster**
- Click "Create"

**For bastion host:**
- Principal ARN: Get it with:
  ```bash
  aws iam list-roles --query "Roles[?starts_with(RoleName, 'storefront-bastion-BastionIAMRole')].Arn" --output text
  ```
- Click "Next"
- Select access policy: **AmazonEKSClusterAdminPolicy**
- Access scope: **Cluster**
- Click "Create"

**Option 2: Using AWS CLI**

```bash
# Get your account ID and username
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
USERNAME=$(aws sts get-caller-identity --query 'Arn' --output text | cut -d'/' -f2)

# Get bastion role ARN
BASTION_ROLE=$(aws iam list-roles --query "Roles[?starts_with(RoleName, 'storefront-bastion-BastionIAMRole')].Arn" --output text)

# Create access entry for your IAM user
aws eks create-access-entry \
  --cluster-name storefront-eks-cluster \
  --principal-arn "arn:aws:iam::${ACCOUNT_ID}:user/${USERNAME}"

aws eks associate-access-policy \
  --cluster-name storefront-eks-cluster \
  --principal-arn "arn:aws:iam::${ACCOUNT_ID}:user/${USERNAME}" \
  --policy-arn arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy \
  --access-scope type=cluster

# Create access entry for bastion role
aws eks create-access-entry \
  --cluster-name storefront-eks-cluster \
  --principal-arn "${BASTION_ROLE}"

aws eks associate-access-policy \
  --cluster-name storefront-eks-cluster \
  --principal-arn "${BASTION_ROLE}" \
  --policy-arn arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy \
  --access-scope type=cluster
```

**Wait for cluster update**: The cluster configuration will update (takes ~2-5 minutes). Wait for the update to complete before proceeding.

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
$INSTANCE_ID=(aws cloudformation describe-stacks --stack-name storefront-bastion --query "Stacks[0].Outputs[?OutputKey=='BastionInstanceId'].OutputValue" --output text)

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

### Step 4: Initialize Database

Before creating secrets, initialize the database schema:

```bash
# Create the storefront_db database and tables
initialize-db

# Verify database was created
DB_HOST=$(aws ssm get-parameter --name /storefront/db-endpoint --query 'Parameter.Value' --output text)
DB_SECRET_ARN=$(aws ssm get-parameter --name /storefront/db-secret-arn --query 'Parameter.Value' --output text)
SECRET_JSON=$(aws secretsmanager get-secret-value --secret-id "$DB_SECRET_ARN" --query SecretString --output text)
DB_PASSWORD=$(echo $SECRET_JSON | jq -r .password)

mysql -h $DB_HOST -u admin -p"$DB_PASSWORD" storefront_db -e "SHOW TABLES;"
# Expected output: admins, deliveries, inventory_changes, order_items, orders, products, users
```

### Step 5: Create Kubernetes Secrets

Create the required secrets manually:

```bash
# Get database credentials from AWS Secrets Manager
DB_SECRET_ARN=$(aws ssm get-parameter --name /storefront/db-secret-arn --query 'Parameter.Value' --output text)
SECRET_JSON=$(aws secretsmanager get-secret-value --secret-id "$DB_SECRET_ARN" --query SecretString --output text)

DB_USERNAME=$(echo $SECRET_JSON | jq -r .username)
DB_PASSWORD=$(echo $SECRET_JSON | jq -r .password)
DB_HOST=$(aws ssm get-parameter --name /storefront/db-endpoint --query 'Parameter.Value' --output text)
DB_PORT="3306"
DB_NAME="storefront_db"
DATABASE_URL="mysql+pymysql://${DB_USERNAME}:${DB_PASSWORD}@${DB_HOST}:${DB_PORT}/${DB_NAME}"

# Create database credentials secret
kubectl create secret generic db-credentials \
  --from-literal=username="$DB_USERNAME" \
  --from-literal=password="$DB_PASSWORD" \
  --from-literal=host="$DB_HOST" \
  --from-literal=port="$DB_PORT" \
  --from-literal=database-url="$DATABASE_URL"

# Create email credentials secret (update with your Gmail credentials)
kubectl create secret generic email-credentials \
  --from-literal=username='your-email@gmail.com' \
  --from-literal=password='your-gmail-app-password' \
  --from-literal=from-email='your-email@gmail.com'

# Verify secrets were created
kubectl get secrets
# Should show: db-credentials, email-credentials
```

**Note**: For email credentials, you need a Gmail App Password. See the "Updating Email Credentials" section below for instructions.

### Step 6: Update Kubernetes Manifests

```bash
# Update deployments.yaml with real ECR URIs
chmod +x scripts/update-manifests.sh
./scripts/update-manifests.sh
```

### Step 7: Deploy Application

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

### Step 8: Get Frontend URL

The frontend service is automatically configured as a LoadBalancer. Get the URL:

```bash
# Wait for Load Balancer to be provisioned (~2-3 minutes)
kubectl get service frontend-service -w

# Once EXTERNAL-IP shows a hostname (not <pending>), press Ctrl+C and run:
LB_URL=$(kubectl get service frontend-service -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
echo "Application URL: http://$LB_URL"
```

### Step 9: Test the Application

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

#### Issue: Database Connection Errors
```bash
# Verify database is accessible from bastion
DB_HOST=$(aws ssm get-parameter --name /storefront/db-endpoint --query 'Parameter.Value' --output text)
DB_SECRET_ARN=$(aws ssm get-parameter --name /storefront/db-secret-arn --query 'Parameter.Value' --output text)
SECRET_JSON=$(aws secretsmanager get-secret-value --secret-id "$DB_SECRET_ARN" --query SecretString --output text)
DB_PASSWORD=$(echo $SECRET_JSON | jq -r .password)

mysql -h $DB_HOST -u admin -p"$DB_PASSWORD" storefront_db -e "SHOW TABLES;"

# If database doesn't exist, run initialize-db
initialize-db
```

#### Issue: Pods Not Picking Up Secret Changes
```bash
# If you update secrets, pods need to be restarted
# Force delete pods to recreate them with new secrets
kubectl delete pod -l app=inventory
kubectl delete pod -l app=orders
kubectl delete pod -l app=delivery
kubectl delete pod -l app=frontend

# Kubernetes will automatically recreate the pods
kubectl get pods -w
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
5. **EKS Access Management**: Manual configuration required for IAM users and bastion role
6. **Database Initialization**: Must run `initialize-db` before deploying applications
7. **Secret Creation**: Manual creation with proper host/port values from SSM parameters
8. **LoadBalancer Type**: Frontend service automatically configured as LoadBalancer
9. **SSM Parameters**: EKS cluster name now stored in SSM Parameter Store
10. **IAM capabilities**: Fixed CAPABILITY_NAMED_IAM for bastion and EKS stacks

### 📁 File Modifications

- **bastion.yml**: Added kubectl and Helm installation in UserData
- **eks-cluster.yml**: Added SSM parameter for cluster name
- **eks-nodegroups.yml**: Changed from t3.micro to t3.small
- **deployments.yaml**: Changed replicas from 2 to 1, health checks to `/api/`
- **services.yaml**: Changed frontend service type to LoadBalancer
- **deploy-infrastructure.ps1**: Automated deployment script (PowerShell)
- **destroy-infrastructure.ps1**: Automated cleanup script (PowerShell)

### 🗑️ Removed Components

- **External Secrets Operator**: Removed due to complexity; using manual secret creation instead
- **external-secrets-iam.yml**: CloudFormation stack no longer needed
- **setup-external-secrets.sh**: Script deleted in favor of manual secret management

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
- **kubectl Cheat Sheet**: https://kubernetes.io/docs/reference/kubectl/cheatsheet/
- **AWS CloudFormation**: https://docs.aws.amazon.com/cloudformation/

For issues or questions, check the Troubleshooting section above or review pod logs.

---

## Summary

This deployment guide reflects all lessons learned from the initial deployment. All known issues have been addressed:

✅ kubectl and Helm pre-installed on bastion
✅ Correct health check endpoints
✅ Sufficient node capacity (t3.small)
✅ Correct IAM capabilities in all stacks
✅ Manual secret creation with proper host/port values
✅ Deployment scripts with proper dependencies
✅ LoadBalancer for frontend access (automatic)
✅ EKS cluster name stored in SSM Parameter Store
✅ Database initialization step documented
✅ EKS access configuration documented (Console and CLI)
✅ Simplified secret management (removed External Secrets Operator)

The deployment requires some manual steps (EKS access configuration, database initialization, secret creation) but is now well-documented and reliable.
