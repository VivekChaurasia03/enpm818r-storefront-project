#!/bin/bash

# Script to update Kubernetes manifests with real ECR URIs

echo "Updating Kubernetes manifests with ECR repository URIs..."

# Get ECR repository URIs from AWS
FRONTEND_ECR=$(aws ssm get-parameter --name /storefront/frontend-ecr-repo-uri --query 'Parameter.Value' --output text)
INVENTORY_ECR=$(aws ssm get-parameter --name /storefront/inventory-service-ecr-repo-uri --query 'Parameter.Value' --output text)
ORDERS_ECR=$(aws ssm get-parameter --name /storefront/orders-service-ecr-repo-uri --query 'Parameter.Value' --output text)
DELIVERY_ECR=$(aws ssm get-parameter --name /storefront/delivery-service-ecr-repo-uri --query 'Parameter.Value' --output text)

echo "ECR Repository URIs:"
echo "Frontend: $FRONTEND_ECR"
echo "Inventory: $INVENTORY_ECR"
echo "Orders: $ORDERS_ECR"
echo "Delivery: $DELIVERY_ECR"

# Update deployments.yaml with real ECR URIs
sed -i.bak "s|your-ecr-repo/frontend:latest|${FRONTEND_ECR}:latest|g" storefront/k8s/deployments.yaml
sed -i.bak "s|your-ecr-repo/inventory-service:latest|${INVENTORY_ECR}:latest|g" storefront/k8s/deployments.yaml
sed -i.bak "s|your-ecr-repo/orders-service:latest|${ORDERS_ECR}:latest|g" storefront/k8s/deployments.yaml
sed -i.bak "s|your-ecr-repo/delivery-service:latest|${DELIVERY_ECR}:latest|g" storefront/k8s/deployments.yaml

echo "✅ Updated deployments.yaml with ECR URIs"
echo "📁 Backup saved as deployments.yaml.bak"

# Show the changes
echo "🔍 Updated image references:"
grep "image:" storefront/k8s/deployments.yaml