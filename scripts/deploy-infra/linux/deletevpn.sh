#!/bin/bash
set -euo pipefail

VPC_ID="$1"

echo "Scanning for ENIs in VPC: $VPC_ID"
ENIS=$(aws ec2 describe-network-interfaces \
    --filters Name=vpc-id,Values="$VPC_ID" \
    --query "NetworkInterfaces[].NetworkInterfaceId" \
    --output text)

if [ -z "$ENIS" ]; then
    echo "No ENIs found in this VPC. You're good."
    exit 0
fi

for ENI in $ENIS; do
    echo "------------------------------------------------------"
    echo "Processing ENI: $ENI"

    DESC=$(aws ec2 describe-network-interfaces \
        --network-interface-id "$ENI" \
        --query "NetworkInterfaces[0].Description" \
        --output text)

    ATTACHMENT=$(aws ec2 describe-network-interfaces \
        --network-interface-id "$ENI" \
        --query "NetworkInterfaces[0].Attachment.AttachmentId" \
        --output text)

    STATUS=$(aws ec2 describe-network-interfaces \
        --network-interface-id "$ENI" \
        --query "NetworkInterfaces[0].Status" \
        --output text)

    echo "Description: $DESC"
    echo "Status     : $STATUS"

    # Warn about special resource types
    if echo "$DESC" | grep -qi "nat"; then
        echo "❌ This ENI belongs to a NAT Gateway. Delete the NAT Gateway first."
        continue
    fi

    if echo "$DESC" | grep -qi "elb"; then
        echo "❌ This ENI belongs to a Load Balancer. Delete the Load Balancer first."
        continue
    fi

    if echo "$DESC" | grep -qi "lambda"; then
        echo "❌ This ENI belongs to a Lambda function. Remove the VPC config or delete the Lambda."
        continue
    fi

    if echo "$DESC" | grep -qi "vpc endpoint"; then
        echo "❌ This ENI belongs to a VPC Endpoint. Delete the endpoint first."
        continue
    fi

    if echo "$DESC" | grep -qi "ecs"; then
        echo "❌ This ENI belongs to an ECS task or ENI trunking. Stop tasks / delete service."
        continue
    fi

    if [ "$ATTACHMENT" != "None" ]; then
        echo "Detaching attachment: $ATTACHMENT"
        aws ec2 detach-network-interface --attachment-id "$ATTACHMENT" || true
        sleep 2
    fi

    echo "Deleting ENI: $ENI"
    aws ec2 delete-network-interface --network-interface-id "$ENI" || {
        echo "❌ Failed to delete ENI (still in use). Manually check it."
        continue
    }

    echo "✔ Deleted ENI: $ENI"
done

echo "------------------------------------------------------"
echo "Done. Re-run the script until all ENIs are cleared."
