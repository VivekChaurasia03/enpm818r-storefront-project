# Storefront - Microservices E-Commerce Application on AWS EKS

A production-ready e-commerce application built with microservices architecture, deployed on Amazon EKS (Elastic Kubernetes Service).

## Architecture

The application consists of:
- **Frontend**: React-based web interface (Nginx)
- **Inventory Service**: Product catalog and stock management (Python/FastAPI)
- **Orders Service**: Order processing and email notifications (Python/FastAPI)
- **Delivery Service**: Delivery tracking and management (Python/FastAPI)
- **Database**: RDS MySQL with AWS Secrets Manager integration

## AWS Infrastructure

- VPC with public and private subnets across 2 Availability Zones
- EKS Cluster (Kubernetes 1.29) with managed node groups
- RDS MySQL database
- ECR repositories for container images
- Bastion host for secure deployment access
- External Secrets Operator for secret management
- Classic Load Balancer for frontend access

## Quick Start

### Prerequisites

- AWS CLI v2 configured with credentials
- AWS Systems Manager Session Manager plugin
- Appropriate AWS permissions (CloudFormation, EKS, RDS, ECR, IAM)

### Deploy Infrastructure

```bash
# Clone the repository
git clone <repository-url>
cd enpm818r-storefront-project

# Deploy all infrastructure (takes ~20-25 minutes)
chmod +x scripts/deploy-infrastructure.sh
./scripts/deploy-infrastructure.sh
```

### Deploy Application

```bash
# Connect to bastion host
INSTANCE_ID=$(aws cloudformation describe-stacks --stack-name storefront-bastion --query "Stacks[0].Outputs[?OutputKey=='BastionInstanceId'].OutputValue" --output text)
aws ssm start-session --target $INSTANCE_ID

# On bastion: Navigate to project and run deployment scripts
cd /opt/enpm818r-storefront-project
./scripts/build-and-push.sh              # Build and push Docker images
./scripts/setup-external-secrets.sh      # Setup secrets
./scripts/update-manifests.sh            # Update k8s manifests
kubectl apply -f storefront/k8s/         # Deploy to Kubernetes

# Expose frontend via LoadBalancer
kubectl patch service frontend-service -p '{"spec":{"type":"LoadBalancer"}}'
kubectl get service frontend-service     # Get the URL
```

### Undeploy Infrastructure

```bash
# Delete all infrastructure (takes ~15-20 minutes)
chmod +x scripts/undeploy-infrastructure.sh
./scripts/undeploy-infrastructure.sh
```

## Documentation

See [COMPLETE_DEPLOYMENT_GUIDE.md](COMPLETE_DEPLOYMENT_GUIDE.md) for comprehensive deployment instructions, troubleshooting, and operational guidance.

## Project Structure

```
.
├── infrastructure/              # CloudFormation templates
│   ├── vpc.yml
│   ├── db.yml
│   ├── ecr-repos.yml
│   ├── bastion.yml
│   ├── eks-cluster.yml
│   ├── eks-nodegroups.yml
│   └── external-secrets-iam.yml
├── scripts/                     # Deployment automation scripts
│   ├── deploy-infrastructure.sh
│   ├── undeploy-infrastructure.sh
│   ├── build-and-push.sh
│   ├── setup-external-secrets.sh
│   └── update-manifests.sh
├── storefront/
│   ├── frontend/               # React frontend
│   ├── backend/
│   │   ├── inventory-service/  # FastAPI microservice
│   │   ├── orders-service/     # FastAPI microservice
│   │   └── delivery-service/   # FastAPI microservice
│   └── k8s/                    # Kubernetes manifests
│       ├── deployments.yaml
│       ├── services.yaml
│       └── external-secrets.yaml
└── COMPLETE_DEPLOYMENT_GUIDE.md # Full documentation

```

## Features

- Microservices architecture with service discovery
- Container orchestration with Kubernetes
- Automated secret management with External Secrets Operator
- Health checks and readiness probes
- Horizontal scalability
- Infrastructure as Code (CloudFormation)
- Secure bastion-based deployment

## Technology Stack

**Frontend**: React, Vite, Nginx
**Backend**: Python, FastAPI, SQLAlchemy
**Database**: MySQL 8.0
**Infrastructure**: AWS (VPC, EKS, RDS, ECR, ALB)
**Container Orchestration**: Kubernetes
**CI/CD**: Automated deployment scripts
**Secret Management**: AWS Secrets Manager + External Secrets Operator

## Cost Estimate

Running 24/7: ~$0.20/hour (~$5/day)
- EKS Cluster: $0.10/hour
- 2x t3.small nodes: $0.04/hour
- RDS: $0.017/hour
- Load Balancer: $0.025/hour
- Bastion: $0.012/hour

## Scaling

```bash
# Scale deployments
kubectl scale deployment inventory-deployment --replicas=2
kubectl scale deployment orders-deployment --replicas=2

# Current node capacity: 2x t3.small = 22 pods total
# Can run 2 replicas of each service comfortably
```

## Monitoring

```bash
# View pod status
kubectl get pods

# Check logs
kubectl logs -l app=frontend --tail=50

# View resource usage
kubectl top nodes
kubectl top pods
```

## Support

For issues or questions:
1. Check [COMPLETE_DEPLOYMENT_GUIDE.md](COMPLETE_DEPLOYMENT_GUIDE.md) troubleshooting section
2. Review pod logs: `kubectl logs <pod-name>`
3. Check events: `kubectl get events --sort-by='.lastTimestamp'`

## Authors

ENPM818R Group Project - Fall 2025

## License

Educational project for ENPM818R course
