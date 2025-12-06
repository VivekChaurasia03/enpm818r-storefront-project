# deploy-infrastructure.ps1
# Deploy all CloudFormation stacks for the storefront project in the correct order

$ErrorActionPreference = "Stop"

Write-Host "Deploying Storefront Infrastructure..."
Write-Host ""

# Get region (fallback to us-east-1)
$AWS_REGION = aws configure get region 2>$null
if (-not $AWS_REGION -or $AWS_REGION -eq "") {
    $AWS_REGION = "us-east-1"
}
Write-Host "Deploying to region: $AWS_REGION"
Write-Host ""

function Wait-Stack {
    param (
        [string]$StackName
    )
    Write-Host "Waiting for stack '$StackName' to complete..."
    try {
        aws cloudformation wait stack-create-complete --stack-name $StackName --region $AWS_REGION
    } catch {
        try {
            aws cloudformation wait stack-update-complete --stack-name $StackName --region $AWS_REGION
        } catch {
            Write-Host "No create/update waiter completed for $StackName - it may already be complete."
        }
    }
    Write-Host "$StackName is ready."
    Write-Host ""
}

# 1. VPC
Write-Host "1. Deploying VPC..."
aws cloudformation deploy --stack-name storefront-vpc --template-file infrastructure/vpc.yml --capabilities CAPABILITY_IAM --region $AWS_REGION
Wait-Stack -StackName "storefront-vpc"

# 2. ECR
Write-Host "2. Deploying ECR Repositories..."
aws cloudformation deploy --stack-name storefront-ecr --template-file infrastructure/ecr-repos.yml --capabilities CAPABILITY_IAM --region $AWS_REGION
Wait-Stack -StackName "storefront-ecr"

# 3. Database
Write-Host "3. Deploying Database..."
aws cloudformation deploy --stack-name storefront-db --template-file infrastructure/db.yml --capabilities CAPABILITY_IAM --region $AWS_REGION
Wait-Stack -StackName "storefront-db"

# 4. Bastion Host
Write-Host "4. Deploying Bastion Host..."
aws cloudformation deploy --stack-name storefront-bastion --template-file infrastructure/bastion.yml --capabilities CAPABILITY_NAMED_IAM --region $AWS_REGION
Wait-Stack -StackName "storefront-bastion"

# 5. EKS Cluster
Write-Host "5. Deploying EKS Cluster (this may take a while)..."
aws cloudformation deploy --stack-name storefront-eks --template-file infrastructure/eks-cluster.yml --capabilities CAPABILITY_NAMED_IAM --region $AWS_REGION
Wait-Stack -StackName "storefront-eks"

# 6. EKS Node Groups
Write-Host "6. Deploying EKS Node Groups..."
aws cloudformation deploy --stack-name storefront-nodegroup --template-file infrastructure/eks-nodegroups.yml --capabilities CAPABILITY_IAM --region $AWS_REGION
Wait-Stack -StackName "storefront-nodegroup"

# 7. EKS Addons (Load Balancer Controller, Cluster Autoscaler)
Write-Host "7. Deploying EKS Addons (Load Balancer Controller, Cluster Autoscaler)..."
aws cloudformation deploy --stack-name storefront-addons --template-file infrastructure/eks-addons.yml --capabilities CAPABILITY_NAMED_IAM --region $AWS_REGION
Wait-Stack -StackName "storefront-addons"

Write-Host ""
Write-Host "SUCCESS: All infrastructure stacks deployed successfully!"
Write-Host ""
Write-Host "=========================================="
Write-Host "IMPORTANT: Next Steps"
Write-Host "=========================================="
Write-Host ""
Write-Host "1. Configure EKS Access (AWS Console - ONE TIME):"
Write-Host "   Go to: AWS Console -> EKS -> storefront-eks-cluster -> Access tab"
Write-Host "   Add TWO access entries with AmazonEKSClusterAdminPolicy:"
Write-Host "   - Your IAM user: arn:aws:iam::257393806342:user/vivek_818r"
Write-Host "   - Bastion role: arn:aws:iam::257393806342:role/storefront-bastion-bastion-role"
Write-Host ""
Write-Host "2. Create email credentials secret (ONE-TIME SETUP):"
Write-Host "   aws secretsmanager create-secret --name storefront/email-credentials \"
Write-Host "     --description 'Email credentials' \"
Write-Host "     --secret-string '{""EMAIL_HOST"":""smtp.gmail.com"",""EMAIL_PORT"":""587"",""EMAIL_USER"":""your@gmail.com"",""EMAIL_PASSWORD"":""your-app-password"",""EMAIL_FROM"":""your@gmail.com""}'"
Write-Host ""
Write-Host "3. Configure kubectl locally:"
Write-Host "   aws eks update-kubeconfig --name storefront-eks-cluster"
Write-Host ""
Write-Host "4. Start bastion session:"
$BASTION_ID = aws cloudformation describe-stacks --stack-name storefront-bastion --query "Stacks[0].Outputs[?OutputKey=='BastionInstanceId'].OutputValue" --output text --region $AWS_REGION
Write-Host "   aws ssm start-session --target $BASTION_ID"
Write-Host ""
Write-Host "5. Inside bastion, run these commands:"
Write-Host "   cd /opt/enpm818r-storefront-project"
Write-Host "   aws eks update-kubeconfig --name storefront-eks-cluster"
Write-Host "   ./scripts/build-and-push.sh"
Write-Host "   initialize-db"
Write-Host "   ./scripts/create-k8s-secrets.sh"
Write-Host "   ./scripts/update-manifests.sh"
Write-Host "   kubectl apply -f storefront/k8s/"
Write-Host ""
Write-Host "For detailed instructions, see COMPLETE_DEPLOYMENT_GUIDE.md"
Write-Host ""
