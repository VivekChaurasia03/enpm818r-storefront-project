# 1. VPC
aws cloudformation deploy \
  --stack-name storefront-vpc \
  --template-file infrastructure/vpc.yml \
  --capabilities CAPABILITY_IAM

# 2. ECR Repositories
aws cloudformation deploy \
  --stack-name storefront-ecr \
  --template-file infrastructure/ecr-repos.yml \
  --capabilities CAPABILITY_IAM

# 3. Database
aws cloudformation deploy \
  --stack-name storefront-db \
  --template-file infrastructure/db.yml \
  --capabilities CAPABILITY_IAM

# 4. Bastion Host (NOTE: CAPABILITY_NAMED_IAM required)
aws cloudformation deploy \
  --stack-name storefront-bastion \
  --template-file infrastructure/bastion.yml \
  --capabilities CAPABILITY_NAMED_IAM

# 5. EKS Cluster (NOTE: CAPABILITY_NAMED_IAM required)
aws cloudformation deploy \
  --stack-name storefront-eks \
  --template-file infrastructure/eks-cluster.yml \
  --capabilities CAPABILITY_NAMED_IAM

# 6. EKS Node Groups
aws cloudformation deploy \
  --stack-name storefront-nodegroup \
  --template-file infrastructure/eks-nodegroups.yml \
  --capabilities CAPABILITY_IAM

# 7. EKS Addons (Load Balancer Controller, Cluster Autoscaler)
aws cloudformation deploy \
  --stack-name storefront-addons \
  --template-file infrastructure/eks-addons.yml \
  --capabilities CAPABILITY_NAMED_IAM