# Kubernetes Deployment Guide

## Overview
This directory contains Kubernetes manifests to deploy the Storefront application to AWS EKS. The setup assumes RDS database is already configured and initialized by your infrastructure team.

## ⚠️ IMPORTANT: Required Customizations Before Deployment

**You MUST update these files before running the deployment scripts:**

### 1. Email Configuration (scripts/create-secrets.sh)
Update lines 29-31 with your email credentials (used by your application for order confirmations, delivery notifications, etc.):

```bash
# CHANGE THESE VALUES:
EMAIL_USER="your-email@gmail.com"        # Your Gmail address
EMAIL_PASSWORD="your-app-password"       # Your Gmail app password (not regular password)
EMAIL_FROM="your-email@gmail.com"        # From email address
```

**Gmail App Password Setup:**
1. Enable 2-factor authentication on your Gmail account
2. Generate an app password: Google Account → Security → App passwords
3. Use the generated 16-character password (not your regular Gmail password)

### 2. AWS Configuration
Ensure these are configured on your system:
- AWS CLI configured with your account credentials
- kubectl configured for your EKS cluster
- Docker installed and running

### 3. System-Specific Requirements
- The infrastructure files are clean (no hardcoded values)
- Scripts automatically pull AWS account ID, region, and RDS details from AWS services
- No manual changes needed in infrastructure/ folder

## Prerequisites

✅ **Infrastructure Already Deployed:**
- AWS EKS cluster is running
- RDS MySQL database is setup and initialized with schema/data
- ECR repositories exist
- ALB Controller is installed on EKS

✅ **Local Requirements:**
- `kubectl` configured for your EKS cluster
- `aws` CLI configured
- Docker installed

## Migration from Docker Compose to EKS

### What Changes:

| Component | Docker Compose | EKS |
|-----------|----------------|-----|
| **Database** | `mysql:3306` (container) | RDS endpoint (external) |
| **Images** | Built locally | Pushed to ECR |
| **Secrets** | Environment vars in docker-compose.yml | Kubernetes Secrets |
| **Service Discovery** | Works via nginx proxy | Works identically via nginx proxy |

### What Stays the Same:

✅ **No Code Changes** - Your application code works identically  
✅ **Service Discovery** - Frontend nginx config works perfectly  
✅ **API Endpoints** - Same `/api/inventory`, `/api/orders`, `/api/delivery`  

## Why No Database Migration Job?

**You DON'T need `db-migration-job.yaml` because:**
- Your RDS is already set up and initialized by infrastructure team
- The database schema and seed data are already there  
- You just need to connect to the existing RDS

**The job was only needed if:**
- You were migrating from scratch
- You needed to run `init.sql` against a fresh RDS instance
- No one else was handling database setup

## Deployment Steps

### Step 1: Get Infrastructure Information

```bash
# Get your RDS endpoint
aws ssm get-parameter --name /storefront/db-endpoint --query 'Parameter.Value' --output text

# Get ECR repository URIs  
aws ssm get-parameter --name /storefront/frontend-ecr-repo-uri --query 'Parameter.Value' --output text
aws ssm get-parameter --name /storefront/inventory-service-ecr-repo-uri --query 'Parameter.Value' --output text
aws ssm get-parameter --name /storefront/orders-service-ecr-repo-uri --query 'Parameter.Value' --output text
aws ssm get-parameter --name /storefront/delivery-service-ecr-repo-uri --query 'Parameter.Value' --output text

# Get database credentials (if you need them)
aws secretsmanager get-secret-value --secret-id $(aws ssm get-parameter --name /storefront/db-secret-arn --query 'Parameter.Value' --output text)
```

### Step 2: Setup AWS Secrets Manager Integration

**Important:** This setup uses AWS Secrets Manager for secure credential management instead of hardcoded secrets.

**What gets automatically created:**
- Database credentials from AWS Secrets Manager
- RDS endpoint from SSM Parameter Store
- Properly formatted DATABASE_URL

**Prerequisites:**
- External Secrets Operator installed on EKS
- IAM Role with IRSA for accessing AWS Secrets Manager
- Database credentials already stored in AWS Secrets Manager (done by infrastructure team)

**Setup External Secrets:**
```bash
# Run the setup script
../scripts/setup-external-secrets.sh
```

**Manual Email Credentials (if not using Secrets Manager for email):**
```bash
kubectl create secret generic email-credentials \
  --from-literal=username='your-email@gmail.com' \
  --from-literal=password='your-app-password' \
  --from-literal=from-email='your-email@gmail.com'
```

### Step 3: Build and Push Images

```bash
# Configure kubectl
aws eks update-kubeconfig --name your-cluster-name --region us-east-1

# Get ECR login
aws ecr get-login-password --region us-east-1 | docker login --username AWS --password-stdin YOUR-ACCOUNT.dkr.ecr.us-east-1.amazonaws.com

# Build and push all services
../scripts/build-and-push.sh

# Or manually:
cd ../frontend && docker build -t YOUR-ECR-URI/frontend:latest . && docker push YOUR-ECR-URI/frontend:latest
cd ../backend/inventory-service && docker build -t YOUR-ECR-URI/inventory:latest . && docker push YOUR-ECR-URI/inventory:latest
# ... repeat for other services
```

### Step 4: Update Deployment Images

Edit `deployments.yaml` and replace these lines:
```yaml
# FROM:
image: your-ecr-repo/frontend:latest
image: your-ecr-repo/inventory-service:latest  
image: your-ecr-repo/orders-service:latest
image: your-ecr-repo/delivery-service:latest

# TO: (your actual ECR URIs)
image: 123456789012.dkr.ecr.us-east-1.amazonaws.com/storefront-frontend:latest
image: 123456789012.dkr.ecr.us-east-1.amazonaws.com/storefront-inventory-service:latest
image: 123456789012.dkr.ecr.us-east-1.amazonaws.com/storefront-orders-service:latest  
image: 123456789012.dkr.ecr.us-east-1.amazonaws.com/storefront-delivery-service:latest
```

Or use the script:
```bash
../scripts/update-manifests.sh
```

### Step 5: Deploy to EKS

```bash
# Deploy External Secrets configuration (pulls from AWS Secrets Manager)
kubectl apply -f external-secrets.yaml

# Verify secrets are created
kubectl get externalsecrets
kubectl get secrets db-credentials

# Deploy services (needed for service discovery)
kubectl apply -f services.yaml

# Deploy applications  
kubectl apply -f deployments.yaml

# Deploy ingress (external access)
kubectl apply -f ingress.yaml

# Check status
kubectl get pods
kubectl get services  
kubectl get ingress
```

### Step 6: Access Your Application

```bash
# Get the ALB URL
kubectl get ingress storefront-ingress -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'

# Your application will be available at:
# http://your-alb-url.us-east-1.elb.amazonaws.com
```

## Files Explained

- **`deployments.yaml`** - Defines pods, containers, resource limits, health checks
- **`services.yaml`** - Enables service discovery (inventory-service, orders-service, etc.)
- **`ingress.yaml`** - Creates AWS Application Load Balancer for external access
- **`external-secrets.yaml`** - ✅ **NEW**: Configures External Secrets Operator to pull from AWS Secrets Manager
- **`secrets-manual-backup.yaml`** - ⚠️ **BACKUP**: Old manual secrets file (not used with AWS Secrets Manager)
- **`db-migration-job.yaml`** - ⚠️ **NOT NEEDED** if RDS is pre-configured

## Service Discovery Magic

Your nginx configuration already works perfectly:

**Frontend nginx.conf:**
```nginx
location /api/inventory/ {
    proxy_pass http://inventory-service/api/;  # ← This works in Kubernetes!
}
```

**How it resolves:**
- Docker Compose: `inventory-service` → container IP
- Kubernetes: `inventory-service` → service IP → pod IPs (load balanced!)

**No changes needed** - same service names, same proxy config!

## Database Connection Flow

**Current (Docker Compose):**
```
App Container → mysql:3306 → Local MySQL Container
```

**New (EKS):**
```
App Pod → RDS Endpoint:3306 → AWS RDS (Multi-AZ, Managed)
```

**Environment Variable Change:**
```yaml
# Old (Docker Compose):
DATABASE_URL: mysql+pymysql://root:root@mysql:3306/storefront_db

# New (EKS with AWS Secrets Manager):
DATABASE_URL: {{ pulled from AWS Secrets Manager automatically }}
```

## AWS Secrets Manager Integration

**How it works:**
1. **Infrastructure team creates** RDS and stores credentials in AWS Secrets Manager
2. **External Secrets Operator** runs in your EKS cluster
3. **IRSA (IAM Roles for Service Accounts)** allows secure access to AWS Secrets Manager
4. **ExternalSecret** custom resource automatically syncs secrets from AWS to Kubernetes
5. **Your pods** use the standard Kubernetes secrets (no code changes!)

**Architecture:**
```
AWS Secrets Manager → External Secrets Operator → Kubernetes Secret → Your Pods
```

**Benefits:**
- ✅ **No hardcoded credentials** in Git or YAML files
- ✅ **Automatic rotation** when secrets change in AWS
- ✅ **Centralized management** via AWS Secrets Manager
- ✅ **Audit logging** of secret access
- ✅ **Fine-grained IAM permissions** per service account

## Troubleshooting

### Check Pod Status
```bash
kubectl get pods
kubectl describe pod <pod-name>
kubectl logs <pod-name>
```

### Check Service Discovery
```bash
# Test internal DNS from a pod
kubectl exec -it <frontend-pod> -- nslookup inventory-service
kubectl exec -it <frontend-pod> -- curl http://inventory-service/api/health
```

### Check Database Connection
```bash
# View logs for database connection issues
kubectl logs -l app=inventory | grep -i database
kubectl logs -l app=orders | grep -i database
kubectl logs -l app=delivery | grep -i database
```

### Common Issues
```bash
# ImagePullBackOff - wrong ECR URI
kubectl describe pod <pod-name>

# CrashLoopBackOff - database connection issues  
kubectl logs <pod-name>

# Service not found - check services.yaml deployed
kubectl get services
```

### Scale Services
```bash
# Scale up for higher load
kubectl scale deployment inventory-deployment --replicas=3
kubectl scale deployment orders-deployment --replicas=3
```

## Security Notes

- **Secrets**: Never commit real secrets to Git
- **Images**: Use specific tags instead of `:latest` in production
- **Network**: All services use ClusterIP (internal only) except frontend via ALB
- **Database**: RDS is in private subnets, only accessible from EKS

## Quick Deployment (TL;DR)

After RDS and AWS infrastructure is set up:

1. **Setup External Secrets:**
   ```bash
   # Install External Secrets Operator and configure AWS integration
   ../scripts/setup-external-secrets.sh
   ```

2. **Update deployments.yaml with real ECR URIs:**
   ```bash
   ../scripts/update-manifests.sh
   ```

3. **Deploy everything:**
   ```bash
   kubectl apply -f external-secrets.yaml  # Pull secrets from AWS
   kubectl apply -f services.yaml          # Service discovery
   kubectl apply -f deployments.yaml       # Applications  
   kubectl apply -f ingress.yaml           # External access
   ```

4. **Verify and get URL:**
   ```bash
   kubectl get externalsecrets              # Check secret sync
   kubectl get pods                         # Check app status
   kubectl get ingress storefront-ingress   # Get ALB URL
   ```

## Next Steps (Production)

1. **Monitoring**: Deploy Prometheus/Grafana
2. **Autoscaling**: Configure Horizontal Pod Autoscaler (HPA)
3. **CI/CD**: Set up GitHub Actions pipeline  
4. **SSL**: Add SSL certificate to ingress
5. **Domain**: Configure custom domain name

## Benefits of This Migration

✅ **Scalability**: Each service can have multiple pods  
✅ **High Availability**: Pods distributed across multiple AZs  
✅ **Managed Database**: RDS handles backups, updates, failover  
✅ **Load Balancing**: ALB distributes traffic, Kubernetes distributes to pods  
✅ **Zero Code Changes**: Same nginx proxy, same service discovery  
✅ **Production Ready**: Health checks, resource limits, secret management