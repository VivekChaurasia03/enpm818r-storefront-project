#!/bin/bash
set -e

# -----------------------------
# Helper function to check if a stack exists
# -----------------------------
stack_exists() {
    aws cloudformation describe-stacks --stack-name "$1" >/dev/null 2>&1
}

# -----------------------------
# Helper function to delete a stack safely
# -----------------------------
delete_stack() {
    local stack_name=$1
    if stack_exists "$stack_name"; then
        echo "$(date +"%Y-%m-%d %H:%M:%S") Deleting stack: $stack_name ..."
        aws cloudformation delete-stack --stack-name "$stack_name"
        # Wait for deletion to complete
        aws cloudformation wait stack-delete-complete --stack-name "$stack_name"
        echo "$(date +"%Y-%m-%d %H:%M:%S") Stack deleted: $stack_name"
    else
        echo "$(date +"%Y-%m-%d %H:%M:%S") Stack $stack_name does not exist, skipping."
    fi
}

# -----------------------------
# Step 1: Delete dependent stacks first (reverse order of creation)
# Parallel deletion for independent stacks
# -----------------------------
delete_stack storefront-bastion &
delete_stack storefront-eks-nodegroups &
delete_stack storefront-eks-addons &

wait  # Wait for all parallel jobs to finish

# -----------------------------
# Step 2: Delete next set of independent stacks
# -----------------------------
delete_stack storefront-db &
delete_stack storefront-ecr-repos &
delete_stack storefront-eks-cluster &

wait

# -----------------------------
# Step 3: Delete VPC last (prerequisite for all others)
# -----------------------------
delete_stack storefront-vpc

echo "$(date +"%Y-%m-%d %H:%M:%S") All CloudFormation stacks processed successfully!"