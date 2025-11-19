#!/bin/bash

# Setup External Secrets Operator for AWS Secrets Manager integration

set -e

echo "🔐 Setting up External Secrets Operator for AWS Secrets Manager..."

# Get cluster information
CLUSTER_NAME=$(aws ssm get-parameter --name /storefront/eks-cluster-name --query 'Parameter.Value' --output text 2>/dev/null || echo "storefront-eks-cluster")
AWS_REGION=$(aws configure get region || echo "us-east-1")
AWS_ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)

echo "📋 Configuration:"
echo "Cluster: $CLUSTER_NAME"
echo "Region: $AWS_REGION"
echo "Account: $AWS_ACCOUNT_ID"

# Configure kubectl
echo "⚙️  Configuring kubectl..."
aws eks update-kubeconfig --name $CLUSTER_NAME --region $AWS_REGION

# Install External Secrets Operator
echo "📦 Installing External Secrets Operator..."
helm repo add external-secrets https://charts.external-secrets.io
helm repo update

# Check if already installed
if helm list -n external-secrets-system | grep -q external-secrets; then
    echo "✅ External Secrets Operator already installed"
else
    echo "🔧 Installing External Secrets Operator..."
    kubectl create namespace external-secrets-system --dry-run=client -o yaml | kubectl apply -f -
    helm install external-secrets external-secrets/external-secrets \
        --namespace external-secrets-system \
        --create-namespace \
        --wait
fi

# Get OIDC provider URL
echo "🔍 Getting OIDC provider information..."
OIDC_URL=$(aws eks describe-cluster --name $CLUSTER_NAME --query 'cluster.identity.oidc.issuer' --output text)
OIDC_ARN="arn:aws:iam::${AWS_ACCOUNT_ID}:oidc-provider/${OIDC_URL#https://}"

echo "OIDC Provider ARN: $OIDC_ARN"

# Deploy IAM role for External Secrets
echo "🔑 Creating IAM role for External Secrets..."
aws cloudformation deploy \
    --template-file infrastructure/external-secrets-iam.yml \
    --stack-name storefront-external-secrets-iam \
    --parameter-overrides \
        EKSClusterName=$CLUSTER_NAME \
        OIDCProviderArn=$OIDC_ARN \
    --capabilities CAPABILITY_NAMED_IAM \
    --region $AWS_REGION

# Get the role ARN
ROLE_ARN=$(aws ssm get-parameter --name /storefront/external-secrets-role-arn --query 'Parameter.Value' --output text)
echo "✅ Created IAM Role: $ROLE_ARN"

# Get secret ARNs
DB_SECRET_ARN=$(aws ssm get-parameter --name /storefront/db-secret-arn --query 'Parameter.Value' --output text)

echo "📝 Updating external-secrets.yaml with real ARNs..."

# Update external-secrets.yaml with real values
sed -i.bak "s|ACCOUNT-ID|${AWS_ACCOUNT_ID}|g" storefront/k8s/external-secrets.yaml
sed -i.bak "s|us-east-1|${AWS_REGION}|g" storefront/k8s/external-secrets.yaml
sed -i.bak "s|arn:aws:iam::ACCOUNT-ID:role/ExternalSecretsRole|${ROLE_ARN}|g" storefront/k8s/external-secrets.yaml
sed -i.bak "s|arn:aws:secretsmanager:us-east-1:ACCOUNT-ID:secret:storefront-db-credentials-XXXXXX|${DB_SECRET_ARN}|g" storefront/k8s/external-secrets.yaml

echo "📦 Deploying External Secrets configuration..."
kubectl apply -f storefront/k8s/external-secrets.yaml

# Wait for secrets to be created
echo "⏳ Waiting for secrets to be synchronized..."
sleep 10

# Check if secrets were created
echo "🔍 Checking secret creation..."
if kubectl get secret db-credentials &>/dev/null; then
    echo "✅ Database credentials secret created successfully"
else
    echo "⚠️  Database credentials secret not yet created. Checking External Secrets logs..."
    kubectl logs -n external-secrets-system -l app.kubernetes.io/name=external-secrets --tail=10
fi

# Create email secrets manually if not using Secrets Manager for email
echo "📧 Setting up email credentials..."
echo "If you want to store email credentials in AWS Secrets Manager, create these secrets:"
echo "- /storefront/email/smtp-username"
echo "- /storefront/email/smtp-password" 
echo "- /storefront/email/from-email"
echo ""
echo "Or create email secrets manually:"
echo "kubectl create secret generic email-credentials \\"
echo "  --from-literal=username='your-email@gmail.com' \\"
echo "  --from-literal=password='your-app-password' \\"
echo "  --from-literal=from-email='your-email@gmail.com'"

echo ""
echo "🎉 External Secrets Operator setup complete!"
echo ""
echo "📋 What was created:"
echo "- External Secrets Operator installed"
echo "- IAM Role: $ROLE_ARN"
echo "- ServiceAccount with IRSA annotation"
echo "- SecretStore for AWS Secrets Manager"
echo "- ExternalSecret for database credentials"
echo ""
echo "🔍 Verify setup:"
echo "kubectl get secrets"
echo "kubectl get externalsecrets"
echo "kubectl describe externalsecret db-credentials-external"