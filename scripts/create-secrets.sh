#!/bin/bash

# Script to create Kubernetes secrets with real RDS values
# Run this after your RDS is deployed

echo "Creating Kubernetes secrets for EKS deployment..."

# Get RDS endpoint from AWS
RDS_ENDPOINT=$(aws ssm get-parameter --name /storefront/db-endpoint --query 'Parameter.Value' --output text)

# Get database credentials from AWS Secrets Manager
DB_SECRET_ARN=$(aws ssm get-parameter --name /storefront/db-secret-arn --query 'Parameter.Value' --output text)
DB_CREDENTIALS=$(aws secretsmanager get-secret-value --secret-id $DB_SECRET_ARN --query 'SecretString' --output text)

# Extract username and password from JSON
DB_USER=$(echo $DB_CREDENTIALS | jq -r '.username')
DB_PASSWORD=$(echo $DB_CREDENTIALS | jq -r '.password')

# Create the database URL
DATABASE_URL="mysql+pymysql://${DB_USER}:${DB_PASSWORD}@${RDS_ENDPOINT}:3306/storefront_db"

# Base64 encode values
RDS_ENDPOINT_B64=$(echo -n "$RDS_ENDPOINT" | base64)
DB_USER_B64=$(echo -n "$DB_USER" | base64)
DB_PASSWORD_B64=$(echo -n "$DB_PASSWORD" | base64)
DATABASE_URL_B64=$(echo -n "$DATABASE_URL" | base64)

# Email credentials (update these with your values)
EMAIL_USER="greycr80@gmail.com"  # Replace with your email
EMAIL_PASSWORD="bikz nofa okpg msdu"  # Replace with your app password
EMAIL_FROM="greycr80@gmail.com"  # Replace with your email

EMAIL_USER_B64=$(echo -n "$EMAIL_USER" | base64)
EMAIL_PASSWORD_B64=$(echo -n "$EMAIL_PASSWORD" | base64)
EMAIL_FROM_B64=$(echo -n "$EMAIL_FROM" | base64)

# Create the secrets YAML file
cat > storefront/k8s/secrets-real.yaml << EOF
# Auto-generated secrets with real values
apiVersion: v1
kind: Secret
metadata:
  name: db-credentials
  labels:
    app: storefront
type: Opaque
data:
  endpoint: $RDS_ENDPOINT_B64
  username: $DB_USER_B64
  password: $DB_PASSWORD_B64
  database-url: $DATABASE_URL_B64

---
apiVersion: v1
kind: Secret
metadata:
  name: email-credentials
  labels:
    app: storefront
type: Opaque
data:
  username: $EMAIL_USER_B64
  password: $EMAIL_PASSWORD_B64
  from-email: $EMAIL_FROM_B64
EOF

echo "✅ Created storefront/k8s/secrets-real.yaml with actual values"
echo "📋 RDS Endpoint: $RDS_ENDPOINT"
echo "📋 Database User: $DB_USER"
echo "⚠️  Don't commit secrets-real.yaml to Git!"

# Test database connection
echo "🔍 Testing database connection..."
mysql -h $RDS_ENDPOINT -u $DB_USER -p$DB_PASSWORD -e "SELECT 'Database connection successful!' as status;"

if [ $? -eq 0 ]; then
    echo "✅ Database connection test passed"
else
    echo "❌ Database connection test failed"
    echo "Check your RDS security groups and network configuration"
fi