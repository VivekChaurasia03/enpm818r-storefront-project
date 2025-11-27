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
sleep 15

# Check if secrets were created
echo "🔍 Checking secret creation..."
if kubectl get secret db-credentials &>/dev/null; then
    echo "✅ Database credentials secret created successfully via External Secrets"
else
    echo "⚠️  External Secrets didn't sync automatically. Creating db-credentials manually..."
    echo "Fetching database secret from AWS Secrets Manager..."

    # Get the secret value from Secrets Manager
    DB_SECRET_NAME=$(aws secretsmanager list-secrets --query "SecretList[?Name=='storefront-db-credentials'].Name" --output text)

    if [ -z "$DB_SECRET_NAME" ]; then
        echo "❌ Error: Could not find storefront-db-credentials in Secrets Manager"
        echo "Please ensure the database stack is deployed correctly"
        exit 1
    fi

    # Retrieve secret values
    SECRET_JSON=$(aws secretsmanager get-secret-value --secret-id $DB_SECRET_NAME --query SecretString --output text)

    DB_USERNAME=$(echo $SECRET_JSON | jq -r .username)
    DB_PASSWORD=$(echo $SECRET_JSON | jq -r .password)
    DB_HOST=$(echo $SECRET_JSON | jq -r .host)
    DB_PORT=$(echo $SECRET_JSON | jq -r .port // "3306")
    DB_NAME="storefront_db"
    DATABASE_URL="mysql+pymysql://${DB_USERNAME}:${DB_PASSWORD}@${DB_HOST}:${DB_PORT}/${DB_NAME}"

    # Create the secret manually
    kubectl create secret generic db-credentials \
        --from-literal=username="$DB_USERNAME" \
        --from-literal=password="$DB_PASSWORD" \
        --from-literal=host="$DB_HOST" \
        --from-literal=port="$DB_PORT" \
        --from-literal=database-url="$DATABASE_URL"

    echo "✅ Database credentials secret created manually from Secrets Manager"
    echo "Note: External Secrets Operator may take time to sync. Manual secret will work for now."
fi

# Create email secrets - use dummy credentials for now (can be updated later)
echo "📧 Setting up email credentials..."
if kubectl get secret email-credentials &>/dev/null; then
    echo "✅ Email credentials secret already exists"
else
    echo "Creating email credentials secret with dummy values..."
    echo "Note: Update these later with real Gmail App Password for email functionality"
    kubectl create secret generic email-credentials \
      --from-literal=username='noreply@example.com' \
      --from-literal=password='dummypassword123' \
      --from-literal=from-email='noreply@example.com'
    echo "✅ Email credentials secret created (with dummy values)"
    echo ""
    echo "To update with real Gmail credentials later, run:"
    echo "kubectl delete secret email-credentials"
    echo "kubectl create secret generic email-credentials \\"
    echo "  --from-literal=username='your-email@gmail.com' \\"
    echo "  --from-literal=password='your-gmail-app-password' \\"
    echo "  --from-literal=from-email='your-email@gmail.com'"
fi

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