#!/bin/bash

# Complete deployment script for EKS
# Run this after all infrastructure is deployed

set -e

echo "🚀 Deploying Storefront application to EKS..."

# Step 1: Update kubeconfig
CLUSTER_NAME=$(aws ssm get-parameter --name /storefront/eks-cluster-name --query 'Parameter.Value' --output text 2>/dev/null || echo "storefront-eks-cluster")
echo "📋 Configuring kubectl for cluster: $CLUSTER_NAME"
aws eks update-kubeconfig --name $CLUSTER_NAME --region $(aws configure get region || echo "us-east-1")

# Step 2: Verify cluster access
echo "🔍 Verifying cluster access..."
kubectl get nodes

# Step 3: Setup External Secrets Operator
echo "🔐 Setting up External Secrets Operator..."
chmod +x scripts/setup-external-secrets.sh
./scripts/setup-external-secrets.sh

# Step 4: Verify secrets are available
echo "🔍 Verifying secrets are created by External Secrets Operator..."
kubectl get externalsecrets
kubectl get secrets db-credentials

# Step 5: Run database migration
echo "🗄️  Running database migration..."
kubectl apply -f storefront/k8s/db-migration-job.yaml
echo "⏳ Waiting for migration job to complete..."
kubectl wait --for=condition=complete --timeout=300s job/db-migration
kubectl logs job/db-migration

# Step 6: Update manifests with ECR URIs
echo "🔄 Updating manifests with ECR URIs..."
chmod +x scripts/update-manifests.sh
./scripts/update-manifests.sh

# Step 7: Deploy services first (needed for service discovery)
echo "🌐 Deploying services..."
kubectl apply -f storefront/k8s/services.yaml

# Step 8: Deploy applications
echo "📦 Deploying applications..."
kubectl apply -f storefront/k8s/deployments.yaml

# Step 9: Wait for deployments to be ready
echo "⏳ Waiting for deployments to be ready..."
kubectl wait --for=condition=available --timeout=300s deployment/frontend-deployment
kubectl wait --for=condition=available --timeout=300s deployment/inventory-deployment
kubectl wait --for=condition=available --timeout=300s deployment/orders-deployment
kubectl wait --for=condition=available --timeout=300s deployment/delivery-deployment

# Step 10: Deploy ingress
echo "🌍 Deploying ingress..."
kubectl apply -f storefront/k8s/ingress.yaml

# Step 11: Get application status
echo "📊 Application Status:"
kubectl get deployments
echo ""
kubectl get services
echo ""
kubectl get ingress

# Step 12: Get ALB URL
echo "🔗 Getting ALB URL..."
ALB_URL=$(kubectl get ingress storefront-ingress -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')
if [ ! -z "$ALB_URL" ]; then
    echo "✅ Application URL: http://$ALB_URL"
    echo "🌐 Try accessing your application at: http://$ALB_URL"
else
    echo "⏳ ALB is still provisioning. Run this to check status:"
    echo "kubectl get ingress storefront-ingress"
fi

# Step 13: Show logs for troubleshooting
echo "📋 Recent logs (last 10 lines per service):"
echo "--- Frontend ---"
kubectl logs -l app=frontend --tail=10
echo "--- Inventory ---"
kubectl logs -l app=inventory --tail=10
echo "--- Orders ---"
kubectl logs -l app=orders --tail=10
echo "--- Delivery ---"
kubectl logs -l app=delivery --tail=10

echo "🎉 Deployment complete!"
echo "📚 Next steps:"
echo "1. Test your application at the ALB URL"
echo "2. Monitor logs with: kubectl logs -f deployment/frontend-deployment"
echo "3. Scale services with: kubectl scale deployment inventory-deployment --replicas=3"