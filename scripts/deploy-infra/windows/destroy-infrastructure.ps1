# destroy-infrastructure.ps1
# Delete all CloudFormation stacks for the storefront project in safe reverse order

$ErrorActionPreference = "Stop"

$AWS_REGION = aws configure get region 2>$null
if (-not $AWS_REGION -or $AWS_REGION -eq "") {
    $AWS_REGION = "us-east-1"
}
Write-Host "Cleaning up Storefront Infrastructure in region: $AWS_REGION"
Write-Host ""

function Remove-Stack {
    param (
        [string]$StackName
    )
    Write-Host "Deleting stack '$StackName'..."
    aws cloudformation delete-stack --stack-name $StackName --region $AWS_REGION
    Write-Host "Waiting for '$StackName' to be deleted..."
    aws cloudformation wait stack-delete-complete --stack-name $StackName --region $AWS_REGION
    Write-Host "Stack '$StackName' deleted."
    Write-Host ""
}

# Order matters: delete dependencies from top to bottom

# 1. Addons
Remove-Stack -StackName "storefront-addons"

# 2. Nodegroups
Remove-Stack -StackName "storefront-nodegroup"

# 3. EKS Cluster
Remove-Stack -StackName "storefront-eks"

# 4. Bastion
Remove-Stack -StackName "storefront-bastion"

# 5. Database
Remove-Stack -StackName "storefront-db"

# 6. ECR (will auto-empty via EmptyOnDelete property)
Remove-Stack -StackName "storefront-ecr"

# 7. VPC
Remove-Stack -StackName "storefront-vpc"

Write-Host "SUCCESS: All storefront stacks deleted successfully."
