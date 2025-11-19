#!/bin/bash

# Script to build and push all container images to ECR

set -e

echo "🔨 Building and pushing container images to ECR..."

# Get AWS account ID and region
AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
AWS_REGION=$(aws configure get region || echo "us-east-1")

echo "AWS Account: $AWS_ACCOUNT_ID"
echo "AWS Region: $AWS_REGION"

# Login to ECR
echo "🔐 Logging into ECR..."
aws ecr get-login-password --region $AWS_REGION | docker login --username AWS --password-stdin $AWS_ACCOUNT_ID.dkr.ecr.$AWS_REGION.amazonaws.com

# Get ECR repository URIs
FRONTEND_ECR=$(aws ssm get-parameter --name /storefront/frontend-ecr-repo-uri --query 'Parameter.Value' --output text)
INVENTORY_ECR=$(aws ssm get-parameter --name /storefront/inventory-service-ecr-repo-uri --query 'Parameter.Value' --output text)
ORDERS_ECR=$(aws ssm get-parameter --name /storefront/orders-service-ecr-repo-uri --query 'Parameter.Value' --output text)
DELIVERY_ECR=$(aws ssm get-parameter --name /storefront/delivery-service-ecr-repo-uri --query 'Parameter.Value' --output text)

# Build and push Frontend
echo "🏗️  Building Frontend..."
cd storefront/frontend
docker build -t $FRONTEND_ECR:latest .
docker push $FRONTEND_ECR:latest
echo "✅ Frontend pushed to $FRONTEND_ECR:latest"
cd ../..

# Build and push Inventory Service
echo "🏗️  Building Inventory Service..."
cd storefront/backend/inventory-service
docker build -t $INVENTORY_ECR:latest .
docker push $INVENTORY_ECR:latest
echo "✅ Inventory Service pushed to $INVENTORY_ECR:latest"
cd ../../..

# Build and push Orders Service
echo "🏗️  Building Orders Service..."
cd storefront/backend/orders-service
docker build -t $ORDERS_ECR:latest .
docker push $ORDERS_ECR:latest
echo "✅ Orders Service pushed to $ORDERS_ECR:latest"
cd ../../..

# Build and push Delivery Service
echo "🏗️  Building Delivery Service..."
cd storefront/backend/delivery-service
docker build -t $DELIVERY_ECR:latest .
docker push $DELIVERY_ECR:latest
echo "✅ Delivery Service pushed to $DELIVERY_ECR:latest"
cd ../../..

echo "🎉 All images built and pushed successfully!"
echo ""
echo "📋 Image URIs:"
echo "Frontend: $FRONTEND_ECR:latest"
echo "Inventory: $INVENTORY_ECR:latest"  
echo "Orders: $ORDERS_ECR:latest"
echo "Delivery: $DELIVERY_ECR:latest"