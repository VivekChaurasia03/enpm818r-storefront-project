#!/bin/bash
# create-k8s-secrets.sh
# This script pulls secrets from AWS Secrets Manager and creates Kubernetes secrets
# Run this script on the bastion host after infrastructure deployment

set -e

echo "=========================================="
echo "Creating Kubernetes Secrets from AWS Secrets Manager"
echo "=========================================="
echo ""

# Get AWS region
AWS_REGION=$(aws configure get region)
if [ -z "$AWS_REGION" ]; then
    AWS_REGION="us-east-1"
fi
echo "Using AWS region: $AWS_REGION"
echo ""

# 1. Get database secret ARN from SSM Parameter Store
echo "1. Retrieving database credentials..."
DB_SECRET_ARN=$(aws ssm get-parameter --name /storefront/db-secret-arn --region $AWS_REGION --query "Parameter.Value" --output text)
DB_ENDPOINT=$(aws ssm get-parameter --name /storefront/db-endpoint --region $AWS_REGION --query "Parameter.Value" --output text)

if [ -z "$DB_SECRET_ARN" ]; then
    echo "ERROR: Failed to retrieve database secret ARN from SSM Parameter Store"
    echo "   Make sure the infrastructure is deployed (storefront-db stack)"
    exit 1
fi

# Get database credentials from Secrets Manager
DB_SECRET=$(aws secretsmanager get-secret-value --secret-id $DB_SECRET_ARN --region $AWS_REGION --query SecretString --output text)
DB_USER=$(echo $DB_SECRET | jq -r '.username')
DB_PASSWORD=$(echo $DB_SECRET | jq -r '.password')

echo "SUCCESS: Database credentials retrieved successfully"
echo "   Endpoint: $DB_ENDPOINT"
echo "   Username: $DB_USER"
echo ""

# 2. Pull email credentials from Secrets Manager
echo "2. Retrieving email credentials from AWS Secrets Manager..."
EMAIL_SECRET=$(aws secretsmanager get-secret-value --secret-id storefront/email-credentials --region $AWS_REGION --query SecretString --output text 2>&1)

if [[ $EMAIL_SECRET == *"ResourceNotFoundException"* ]]; then
    echo "ERROR: Email credentials secret not found in Secrets Manager"
    echo ""
    echo "Please create the email credentials secret first by running this command locally:"
    echo ""
    echo "aws secretsmanager create-secret \\"
    echo "  --name storefront/email-credentials \\"
    echo "  --description 'Email credentials for Storefront application' \\"
    echo "  --secret-string '{\"EMAIL_HOST\":\"smtp.gmail.com\",\"EMAIL_PORT\":\"587\",\"EMAIL_USER\":\"your-email@gmail.com\",\"EMAIL_PASSWORD\":\"your-app-password\",\"EMAIL_FROM\":\"your-email@gmail.com\"}' \\"
    echo "  --region $AWS_REGION"
    echo ""
    exit 1
fi

# Parse JSON and extract values
EMAIL_HOST=$(echo $EMAIL_SECRET | jq -r '.EMAIL_HOST')
EMAIL_PORT=$(echo $EMAIL_SECRET | jq -r '.EMAIL_PORT')
EMAIL_USER=$(echo $EMAIL_SECRET | jq -r '.EMAIL_USER')
EMAIL_PASSWORD=$(echo $EMAIL_SECRET | jq -r '.EMAIL_PASSWORD')
EMAIL_FROM=$(echo $EMAIL_SECRET | jq -r '.EMAIL_FROM')

echo "SUCCESS: Email credentials retrieved successfully"
echo "   Host: $EMAIL_HOST"
echo "   Port: $EMAIL_PORT"
echo "   User: $EMAIL_USER"
echo "   From: $EMAIL_FROM"
echo ""

# 3. Create Kubernetes secret for database
echo "3. Creating Kubernetes secret 'db-credentials'..."

# Check if secret already exists
if kubectl get secret db-credentials &> /dev/null; then
    echo "   Secret 'db-credentials' already exists. Deleting and recreating..."
    kubectl delete secret db-credentials
fi

kubectl create secret generic db-credentials \
    --from-literal=DB_HOST=$DB_ENDPOINT \
    --from-literal=DB_PORT=3306 \
    --from-literal=DB_NAME=storefront \
    --from-literal=DB_USER=$DB_USER \
    --from-literal=DB_PASSWORD=$DB_PASSWORD

echo "SUCCESS: Kubernetes secret 'db-credentials' created successfully"
echo ""

# 4. Create Kubernetes secret for email
echo "4. Creating Kubernetes secret 'email-credentials'..."

# Check if secret already exists
if kubectl get secret email-credentials &> /dev/null; then
    echo "   Secret 'email-credentials' already exists. Deleting and recreating..."
    kubectl delete secret email-credentials
fi

kubectl create secret generic email-credentials \
    --from-literal=EMAIL_HOST=$EMAIL_HOST \
    --from-literal=EMAIL_PORT=$EMAIL_PORT \
    --from-literal=EMAIL_USER=$EMAIL_USER \
    --from-literal=EMAIL_PASSWORD=$EMAIL_PASSWORD \
    --from-literal=EMAIL_FROM=$EMAIL_FROM

echo "SUCCESS: Kubernetes secret 'email-credentials' created successfully"
echo ""

# 5. Verify secrets were created
echo "5. Verifying Kubernetes secrets..."
echo ""
kubectl get secrets db-credentials email-credentials
echo ""

echo "=========================================="
echo "SUCCESS: All Kubernetes secrets created successfully!"
echo "=========================================="
echo ""
echo "You can now deploy the application:"
echo "  ./scripts/update-manifests.sh"
echo "  kubectl apply -f storefront/k8s/"
echo ""
