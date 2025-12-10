# deploy-infrastructure.ps1
# Deploy all CloudFormation stacks for the storefront project in the correct order
# Usage: .\deploy-infrastructure.ps1 [-Profile <profile-name>]

param(
    [string]$Profile = ""
)

$ErrorActionPreference = "Stop"

Write-Host "Deploying Storefront Infrastructure..."
Write-Host ""

# Build AWS CLI profile argument if profile is specified
$PROFILE_ARGS = @()
if ($Profile -ne "") {
    $PROFILE_ARGS = @("--profile", $Profile)
    Write-Host "Using AWS Profile: $Profile"
}

# Get region (fallback to us-east-1)
if ($Profile -ne "") {
    $AWS_REGION = aws configure get region --profile $Profile 2>$null
} else {
    $AWS_REGION = aws configure get region 2>$null
}
if (-not $AWS_REGION -or $AWS_REGION -eq "") {
    $AWS_REGION = "us-east-1"
}
Write-Host "Deploying to region: $AWS_REGION"
Write-Host ""

function Wait-Stack {
    param (
        [string]$StackName,
        [array]$ProfileArgs
    )
    Write-Host "Waiting for stack '$StackName' to complete..."
    try {
        $waitArgs = @("cloudformation", "wait", "stack-create-complete", "--stack-name", $StackName, "--region", $AWS_REGION)
        if ($ProfileArgs.Count -gt 0) {
            $waitArgs += $ProfileArgs
        }
        aws @waitArgs
    } catch {
        try {
            $waitArgs = @("cloudformation", "wait", "stack-update-complete", "--stack-name", $StackName, "--region", $AWS_REGION)
            if ($ProfileArgs.Count -gt 0) {
                $waitArgs += $ProfileArgs
            }
            aws @waitArgs
        } catch {
            Write-Host "No create/update waiter completed for $StackName - it may already be complete."
        }
    }
    Write-Host "$StackName is ready."
    Write-Host ""
}

# 1. VPC
Write-Host "1. Deploying VPC..."
$deployArgs = @("cloudformation", "deploy", "--stack-name", "storefront-vpc", "--template-file", "infrastructure/vpc.yml", "--capabilities", "CAPABILITY_IAM", "--region", $AWS_REGION)
if ($PROFILE_ARGS.Count -gt 0) {
    $deployArgs += $PROFILE_ARGS
}
aws @deployArgs
Wait-Stack -StackName "storefront-vpc" -ProfileArgs $PROFILE_ARGS

# 2. ECR
Write-Host "2. Deploying ECR Repositories..."
$deployArgs = @("cloudformation", "deploy", "--stack-name", "storefront-ecr", "--template-file", "infrastructure/ecr-repos.yml", "--capabilities", "CAPABILITY_IAM", "--region", $AWS_REGION)
if ($PROFILE_ARGS.Count -gt 0) {
    $deployArgs += $PROFILE_ARGS
}
aws @deployArgs
Wait-Stack -StackName "storefront-ecr" -ProfileArgs $PROFILE_ARGS

# 3. Database
Write-Host "3. Deploying Database..."
$deployArgs = @("cloudformation", "deploy", "--stack-name", "storefront-db", "--template-file", "infrastructure/db.yml", "--capabilities", "CAPABILITY_IAM", "--region", $AWS_REGION)
if ($PROFILE_ARGS.Count -gt 0) {
    $deployArgs += $PROFILE_ARGS
}
aws @deployArgs
Wait-Stack -StackName "storefront-db" -ProfileArgs $PROFILE_ARGS

# 4. Bastion Host
Write-Host "4. Deploying Bastion Host..."
$deployArgs = @("cloudformation", "deploy", "--stack-name", "storefront-bastion", "--template-file", "infrastructure/bastion.yml", "--capabilities", "CAPABILITY_NAMED_IAM", "--region", $AWS_REGION)
if ($PROFILE_ARGS.Count -gt 0) {
    $deployArgs += $PROFILE_ARGS
}
aws @deployArgs
Wait-Stack -StackName "storefront-bastion" -ProfileArgs $PROFILE_ARGS

# 5. EKS Cluster
Write-Host "5. Deploying EKS Cluster (this may take a while)..."
$deployArgs = @("cloudformation", "deploy", "--stack-name", "storefront-eks", "--template-file", "infrastructure/eks-cluster.yml", "--capabilities", "CAPABILITY_NAMED_IAM", "--region", $AWS_REGION)
if ($PROFILE_ARGS.Count -gt 0) {
    $deployArgs += $PROFILE_ARGS
}
aws @deployArgs
Wait-Stack -StackName "storefront-eks" -ProfileArgs $PROFILE_ARGS

# 6. EKS Node Groups
Write-Host "6. Deploying EKS Node Groups..."
$deployArgs = @("cloudformation", "deploy", "--stack-name", "storefront-nodegroup", "--template-file", "infrastructure/eks-nodegroups.yml", "--capabilities", "CAPABILITY_IAM", "--region", $AWS_REGION)
if ($PROFILE_ARGS.Count -gt 0) {
    $deployArgs += $PROFILE_ARGS
}
aws @deployArgs
Wait-Stack -StackName "storefront-nodegroup" -ProfileArgs $PROFILE_ARGS

# 7. EKS Addons (Load Balancer Controller, Cluster Autoscaler)
Write-Host "7. Deploying EKS Addons (Load Balancer Controller, Cluster Autoscaler)..."
$deployArgs = @("cloudformation", "deploy", "--stack-name", "storefront-addons", "--template-file", "infrastructure/eks-addons.yml", "--capabilities", "CAPABILITY_NAMED_IAM", "--region", $AWS_REGION)
if ($PROFILE_ARGS.Count -gt 0) {
    $deployArgs += $PROFILE_ARGS
}
aws @deployArgs
Wait-Stack -StackName "storefront-addons" -ProfileArgs $PROFILE_ARGS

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
$bastionArgs = @("cloudformation", "describe-stacks", "--stack-name", "storefront-bastion", "--query", "Stacks[0].Outputs[?OutputKey=='BastionInstanceId'].OutputValue", "--output", "text", "--region", $AWS_REGION)
if ($PROFILE_ARGS.Count -gt 0) {
    $bastionArgs += $PROFILE_ARGS
}
$BASTION_ID = aws @bastionArgs
if ($PROFILE_ARGS.Count -gt 0) {
    Write-Host "   aws ssm start-session --target $BASTION_ID --profile $Profile"
} else {
    Write-Host "   aws ssm start-session --target $BASTION_ID"
}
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
