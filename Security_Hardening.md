# Security Hardening Implementation Log

This document tracks all security hardening changes implemented for the Storefront EKS project.

---

## 1. Add .dockerignore Files

**Status:** ✅ Completed

### Security Change Implemented

Added `.dockerignore` files to all microservices to exclude unnecessary files from Docker build context.

**Files Created:**
- `storefront/backend/inventory-service/.dockerignore`
- `storefront/backend/orders-service/.dockerignore`
- `storefront/backend/delivery-service/.dockerignore`
- `storefront/frontend/.dockerignore`

### Infrastructure Before vs After

#### **BEFORE:**
- ❌ No `.dockerignore` files
- ❌ Docker build context included ALL files (`.git/`, `__pycache__/`, `node_modules/`, `.env`, `README.md`, etc.)
- ❌ Larger images, slower builds, security risk from sensitive files

#### **AFTER:**
- ✅ `.dockerignore` files present in all 4 services
- ✅ Excludes: Git files, cache files, virtual environments, IDE configs, documentation, `.env` files, test artifacts
- ✅ Smaller images, faster builds, improved security

### Significance and Why We Need This

- **Security:** Prevents sensitive data leakage (`.env`, credentials) and reduces attack surface
- **Performance:** Smaller build context = faster builds and smaller images
- **Best Practice:** Industry standard Docker practice
- **Compliance:** Addresses Image and Supply Chain Security requirements

### Verification

**Test Command:**
```bash
cd storefront/backend/inventory-service
docker build -t test-inventory:local .
docker run --rm test-inventory:local ls -la /app
docker run --rm test-inventory:local sh -c "ls -la /app | grep -E '(\.git|__pycache__|\.env|README)'"
```

**Cleanup Command:**
```bash
docker rmi test-inventory:local
```

**Expected Results:**
- ✅ Build succeeds
- ✅ Only `app/` and `requirements.txt` in image
- ✅ No excluded files present (grep returns nothing)

### Verification Results

**Status:** ✅ **VERIFIED AND WORKING**

- ✅ `.dockerignore` loaded successfully
- ✅ Build context: 11.01kB (small)
- ✅ Only necessary files in image (`app/`, `requirements.txt`)
- ✅ Excluded files confirmed NOT present

---

## 2. Enable EKS Control Plane Logging

**Status:** ✅ Completed

### Security Change Implemented

Enabled EKS Control Plane Logging to send cluster audit logs to CloudWatch Logs for security monitoring and compliance.

**Files Modified:**
- `infrastructure/eks-cluster.yml` - Added `Logging` configuration

### Infrastructure Before vs After

#### **BEFORE:**
- ❌ No control plane logging enabled
- ❌ No audit trail for API requests, authentication, or cluster operations
- ❌ Cannot investigate security incidents or compliance violations
- ❌ No visibility into who accessed the cluster and what actions were performed

#### **AFTER:**
- ✅ Control plane logging enabled for all components:
  - `api` - API server requests
  - `audit` - Security audit events
  - `authenticator` - Authentication decisions
  - `controllerManager` - Controller operations
  - `scheduler` - Pod scheduling decisions
- ✅ Logs sent to CloudWatch Logs automatically
- ✅ Audit trail for security investigations and compliance

### Significance and Why We Need This

- **Security:** Enables detection of unauthorized access, suspicious activities, and security incidents
- **Compliance:** Required audit trail for security compliance (SOC 2, PCI-DSS, etc.)
- **Forensics:** Investigate security breaches and understand what happened
- **Monitoring:** Track cluster access patterns and operational events
- **Compliance:** Addresses Cluster and Node Security requirements

### Verification

**Test Command:**
```bash
# Check if logging is enabled (after CloudFormation update)
aws eks describe-cluster --name storefront-eks-cluster --region us-east-1 \
  --query 'cluster.logging.clusterLogging[0].enabled' --output text

# List CloudWatch log groups created
aws logs describe-log-groups --log-group-name-prefix "/aws/eks/storefront-eks-cluster" \
  --region us-east-1 --query 'logGroups[*].logGroupName' --output table
```

**Cleanup Command:**
```bash
# No cleanup needed - logging is a feature, not a resource
# To disable: Update CloudFormation stack with Logging removed
```

**Expected Results:**
- ✅ `enabled` returns `True`
- ✅ 5 CloudWatch log groups exist (api, audit, authenticator, controllerManager, scheduler)
- ✅ Logs appear in CloudWatch Logs console

### Verification Results

**Status:** ⏳ **PENDING DEPLOYMENT**

- ⏳ Requires CloudFormation stack update
- ⏳ CloudWatch log groups will be created automatically by EKS
- ⏳ Logs will start appearing after cluster update completes

---

## 3. Restrict EKS API Endpoint Access

**Status:** ✅ Completed

### Security Change Implemented

Restricted EKS API endpoint to private access only, preventing public internet access to the Kubernetes API server.

**Files Modified:**
- `infrastructure/eks-cluster.yml` - Changed endpoint access configuration

### Infrastructure Before vs After

#### **BEFORE:**
- ❌ `EndpointPublicAccess: true` - API server accessible from internet
- ❌ `EndpointPrivateAccess: false` - No private access
- ❌ Security risk: Anyone with credentials could access cluster from internet
- ❌ No network-level protection

#### **AFTER:**
- ✅ `EndpointPublicAccess: false` - API server NOT accessible from internet
- ✅ `EndpointPrivateAccess: true` - Only accessible from within VPC
- ✅ Network-level security: API only accessible from bastion or VPC resources
- ✅ Reduced attack surface

### Significance and Why We Need This

- **Security:** Prevents unauthorized internet access to Kubernetes API
- **Network Isolation:** API only accessible from trusted VPC resources
- **Compliance:** Required for security best practices and compliance
- **Defense in Depth:** Network-level security in addition to authentication

### Verification

**Test Command:**
```bash
# Check endpoint access configuration
aws eks describe-cluster --name storefront-eks-cluster --region us-east-1 \
  --query 'cluster.resourcesVpcConfig.{PublicAccess:endpointPublicAccess,PrivateAccess:endpointPrivateAccess}' \
  --output table
```

**Cleanup Command:**
```bash
# No cleanup needed - this is a security configuration
```

**Expected Results:**
- ✅ `PublicAccess` returns `False`
- ✅ `PrivateAccess` returns `True`
- ✅ API only accessible from bastion/VPC

### Verification Results

**Status:** ⏳ **PENDING DEPLOYMENT**

- ⏳ Requires CloudFormation stack update
- ⏳ Note: After update, kubectl will only work from bastion or VPC resources

---

## 4. Make ECR Tags Immutable

**Status:** ✅ Completed

### Security Change Implemented

Changed ECR repositories to use immutable image tags, preventing image tampering and ensuring image integrity.

**Files Modified:**
- `infrastructure/ecr-repos.yml` - Changed `ImageTagMutability` from `MUTABLE` to `IMMUTABLE` for all 4 repositories

### Infrastructure Before vs After

#### **BEFORE:**
- ❌ `ImageTagMutability: MUTABLE` - Tags could be overwritten
- ❌ Security risk: Images could be replaced with malicious versions
- ❌ No protection against image tampering
- ❌ Same tag could point to different images over time

#### **AFTER:**
- ✅ `ImageTagMutability: IMMUTABLE` - Tags cannot be overwritten
- ✅ Image integrity: Once pushed, image cannot be modified
- ✅ Prevents tampering: Same tag always points to same image
- ✅ Supply chain security: Ensures image authenticity

### Significance and Why We Need This

- **Security:** Prevents image tampering and supply chain attacks
- **Integrity:** Ensures same tag always points to same image
- **Compliance:** Required for image and supply chain security
- **Best Practice:** Industry standard for production container registries

### Verification

**Test Command:**
```bash
# Check tag mutability for all repositories
aws ecr describe-repositories --region us-east-1 \
  --repository-names storefront-frontend storefront-inventory-service storefront-orders-service storefront-delivery-service \
  --query 'repositories[*].{Name:repositoryName,Mutability:imageTagMutability}' \
  --output table
```

**Cleanup Command:**
```bash
# No cleanup needed - this is a security configuration
```

**Expected Results:**
- ✅ All repositories show `IMMUTABLE` for `Mutability`
- ✅ Cannot push same tag twice (will get error)

### Verification Results

**Status:** ⏳ **PENDING DEPLOYMENT**

- ⏳ Requires CloudFormation stack update
- ⏳ Note: After update, cannot overwrite existing tags (must use new tags)

---
