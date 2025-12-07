#!/bin/bash
set -e

# -----------------------------
# Determine the base template directory
# -----------------------------
TEMPLATE_DIR="$HOME/enpm818r-storefront-project/infrastructure"

# -----------------------------
# Helper function to deploy a stack safely
# -----------------------------
deploy_stack() {
    local stack_name=$1
    local template_file=$2

    echo "$(date +"%Y-%m-%d %H:%M:%S") Deploying stack: $stack_name from $template_file ..."

    # Deploy the stack
    aws cloudformation deploy \
        --stack-name "$stack_name" \
        --template-file "$template_file" \
        --capabilities CAPABILITY_NAMED_IAM

    # Wait for stack to finish deploying (create or update)
    aws cloudformation wait stack-create-complete --stack-name "$stack_name" 2>/dev/null || \
    aws cloudformation wait stack-update-complete --stack-name "$stack_name" 2>/dev/null

    echo "$(date +"%Y-%m-%d %H:%M:%S") Stack deployed: $stack_name"
}

# -----------------------------
# Step 1: Deploy prerequisite stack first
# -----------------------------
deploy_stack storefront-vpc "$TEMPLATE_DIR/vpc.yml"

# -----------------------------
# Step 2: Deploy independent stacks in parallel
# DB, ECR, EKS cluster
# -----------------------------
deploy_stack storefront-db "$TEMPLATE_DIR/db.yml" &
deploy_stack storefront-ecr-repos "$TEMPLATE_DIR/ecr-repos.yml" &
deploy_stack storefront-eks-cluster "$TEMPLATE_DIR/eks-cluster.yml" &

# Wait for parallel jobs to finish
wait

# -----------------------------
# Step 3: Deploy dependent stacks sequentially
# Bastion, EKS nodegroups, and EKS addons
# -----------------------------
deploy_stack storefront-bastion "$TEMPLATE_DIR/bastion.yml" &
deploy_stack storefront-eks-nodegroups "$TEMPLATE_DIR/eks-nodegroups.yml" &
deploy_stack storefront-eks-addons "$TEMPLATE_DIR/eks-addons.yml" &

wait

echo "$(date +"%Y-%m-%d %H:%M:%S") All CloudFormation stacks deployed successfully!"