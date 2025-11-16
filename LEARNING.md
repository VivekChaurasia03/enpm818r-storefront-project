# ENPM818R Project Learning Guide

## Project Overview & Expectations

This document consolidates key learnings about our **E-Commerce Microservices Platform** project and the journey from our current Docker Compose setup to a production-ready EKS deployment.

### Project Scope (from ENPM818R PDF)
- **Duration**: 5 weeks
- **Team Size**: 5-6 students
- **Goal**: Deploy a cloud-native microservices application on AWS EKS with full CI/CD, monitoring, and security

### Current State vs Target State

| Aspect | Current (Local Development) | Target (Production EKS) |
|--------|----------------------------|-------------------------|
| **Orchestration** | Docker Compose | Kubernetes on AWS EKS |
| **Networking** | Fixed ports (3000, 5001-5003) | Service Discovery + Ingress |
| **Database** | Local MySQL with init.sql | AWS RDS + Migration Scripts |
| **Scaling** | Single container per service | Horizontal Pod Autoscaling |
| **Load Balancing** | None | AWS Application Load Balancer |
| **Security** | Basic container isolation | RBAC, Network Policies, Secrets |
| **Monitoring** | Docker logs | Prometheus + Grafana + CloudWatch |
| **Deployment** | Manual docker-compose up | CI/CD Pipeline |

## Key Technical Concepts

### 1. Infrastructure as Code (CloudFormation vs Containerization)

#### The Paradigm Shift
```
Local Development:
Docker Compose → Containers → Application

Production Deployment:
CloudFormation → AWS Infrastructure → EKS → Kubernetes → Pods → Application
```

#### CloudFormation's Role
- **Infrastructure Layer**: Provisions VPC, subnets, security groups
- **EKS Cluster**: Creates managed Kubernetes control plane
- **Supporting Services**: RDS database, ECR repositories, IAM roles
- **Network Setup**: Load balancers, routing, DNS

#### Kubernetes' Role
- **Application Orchestration**: Manages container lifecycle
- **Service Discovery**: DNS-based service communication
- **Scaling**: Horizontal and vertical pod scaling
- **Configuration**: ConfigMaps, Secrets, persistent volumes

### 2. Database Migration from Docker to Cloud

#### Current Approach (Docker Compose)
```yaml
mysql:
  volumes:
    - ./init.sql:/docker-entrypoint-initdb.d/init.sql  # Direct file mount
```

#### Cloud Approaches

##### Option A: RDS + Application-Level Migration (Recommended)
```yaml
# CloudFormation creates RDS instance
DBInstance:
  Type: AWS::RDS::DBInstance
  Properties:
    Engine: mysql
    # No initial data - handled by application
```

**Implementation Strategy:**
- Use migration tools (Flyway, Liquibase, Alembic)
- Init containers in Kubernetes
- Application startup checks and schema creation

##### Option B: Kubernetes Job for Setup
```yaml
apiVersion: batch/v1
kind: Job
metadata:
  name: db-setup
spec:
  template:
    spec:
      containers:
      - name: db-setup
        image: mysql:8.0
        command: ["mysql"]
        args: ["-h", "rds-endpoint", "-u", "admin", "-e", "source /scripts/init.sql"]
```

**Benefits of Migration-Based Approach:**
- Version controlled schema changes
- Environment agnostic
- Handles schema evolution
- CI/CD integration

### 3. Service Discovery & Scalability in EKS

#### The Scaling Challenge
Current frontend hardcodes endpoints:
```javascript
// ❌ Won't work in EKS
const API_BASE = "http://localhost:5002/api"
```

#### Kubernetes Solution: Service Discovery

##### Internal Load Balancing
```yaml
apiVersion: v1
kind: Service
metadata:
  name: inventory-service  # Becomes DNS hostname
spec:
  selector:
    app: inventory
  ports:
  - port: 80
    targetPort: 5002
```

Frontend calls become:
```javascript
// ✅ Kubernetes DNS resolution
const API_BASE = "http://inventory-service/api"
```

##### Horizontal Pod Autoscaling
```yaml
apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: inventory-hpa
spec:
  scaleTargetRef:
    kind: Deployment
    name: inventory-deployment
  minReplicas: 2
  maxReplicas: 10
  metrics:
  - type: Resource
    resource:
      name: cpu
      target:
        averageUtilization: 70
```

##### The Magic of Pod Distribution
```
Frontend Request: http://inventory-service/api/products

Kubernetes Service (inventory-service):
├── Pod 1: inventory-app-xyz123 (IP: 10.1.1.5)  ← Load balanced
├── Pod 2: inventory-app-abc456 (IP: 10.1.1.8)  ← automatically
└── Pod 3: inventory-app-def789 (IP: 10.1.1.12) ← between pods
```

##### External Access via AWS Load Balancer
```yaml
apiVersion: networking.k8s.io/v1
kind: Ingress
metadata:
  annotations:
    kubernetes.io/ingress.class: alb
    alb.ingress.kubernetes.io/scheme: internet-facing
spec:
  rules:
  - host: storefront.yourdomain.com
    http:
      paths:
      - path: /
        backend:
          service:
            name: frontend-service
            port: 80
      - path: /api/inventory
        backend:
          service:
            name: inventory-service
            port: 80
```

## Project Migration Strategy

### Phase 1: Infrastructure Setup (Week 3)
1. **VPC and Networking**: Deploy vpc.yml CloudFormation template
2. **EKS Cluster**: Deploy eks-cluster.yml and eks-nodegroups.yml
3. **Database**: Deploy db.yml (RDS MySQL)
4. **Container Registry**: Deploy ecr-repos.yml
5. **EKS Add-ons**: Deploy eks-addons.yml (ALB Controller, etc.)

### Phase 2: Application Adaptation (Week 4)
1. **Service Configuration**: Update applications for Kubernetes
   ```javascript
   // Frontend environment-based configuration
   const API_ENDPOINTS = {
     inventory: process.env.REACT_APP_INVENTORY_URL || "http://inventory-service/api",
     orders: process.env.REACT_APP_ORDERS_URL || "http://orders-service/api",
     delivery: process.env.REACT_APP_DELIVERY_URL || "http://delivery-service/api"
   };
   ```

2. **Database Migration**: 
   - Create migration scripts from current init.sql
   - Implement init containers or startup migration logic
   - Test with RDS connection

3. **Kubernetes Manifests**: Create deployment, service, and ingress YAML files

### Phase 3: CI/CD and Monitoring (Week 5)
1. **CI/CD Pipeline**: GitHub Actions for build → ECR → EKS deployment
2. **Monitoring Stack**: Prometheus + Grafana deployment
3. **Security Implementation**: RBAC, Network Policies, Secrets management

## Technical Requirements Checklist

### Infrastructure ✅ (We have templates)
- [x] AWS EKS cluster (CloudFormation templates ready)
- [x] At least 3 worker nodes (eks-nodegroups.yml)
- [x] IAM roles for nodes and service accounts
- [x] VPC with private and public subnets

### Application Architecture 🔄 (In Progress)
- [x] Minimum of 3 microservices (frontend, inventory, orders, delivery)
- [x] Each service containerized (Dockerfiles exist)
- [ ] Ingress Controller (ALB) - **Need to implement**
- [ ] Persistent storage (RDS) - **Need to connect**
- [ ] Secrets management - **Need to implement**

### Automation ⏳ (To Do)
- [ ] CI/CD pipeline (GitHub Actions)
- [ ] Automated build → push → deploy workflow

### Observability ⏳ (To Do)
- [ ] Application logs via CloudWatch
- [ ] Metrics dashboards (Prometheus/Grafana)
- [ ] Health checks and rolling updates

## Key Learning Points

### 1. Abstraction Layers
- **Docker Compose**: Direct container orchestration
- **Kubernetes**: Abstract workload management with services
- **CloudFormation**: Infrastructure abstraction

### 2. Service Communication Evolution
```
Docker Compose:    container_name:port
Kubernetes:        service-name:port (DNS resolution)
Production:        Load balanced across multiple pods
```

### 3. Configuration Management
```
Local:    Environment variables in docker-compose.yml
K8s:      ConfigMaps + Secrets + Environment variables
Cloud:    AWS Secrets Manager + Parameter Store integration
```

### 4. Security Model
```
Local:    Basic container isolation
K8s:      RBAC + Network Policies + Pod Security Standards
Cloud:    + IAM + Security Groups + AWS GuardDuty
```

## Next Steps for Team

### Immediate Actions (This Week)
1. **Infrastructure Deployment**: Deploy CloudFormation templates in sequence
2. **Application Configuration**: Update service URLs for Kubernetes
3. **Database Migration**: Convert init.sql to migration scripts

### Week 4 Focus
1. **Kubernetes Deployment**: Create and test K8s manifests
2. **Service Integration**: Ensure inter-service communication works
3. **Load Testing**: Verify scaling behavior

### Week 5 Focus
1. **CI/CD Pipeline**: Automate deployment process
2. **Monitoring**: Deploy observability stack
3. **Documentation**: Final project documentation and demo prep

## Resources and References

- **Project PDF**: ENPM818R Group Project guidelines
- **Current Codebase**: Fully functional Docker Compose setup
- **CloudFormation Templates**: Ready for infrastructure deployment
- **AWS EKS Documentation**: For Kubernetes best practices
- **Kubernetes Documentation**: For service discovery and scaling concepts

---

## Detailed Migration Strategy: Docker Compose to AWS EKS

### Architecture Comparison

#### Current Docker Compose Architecture
```
┌─────────────────────────────────────────────────────────────┐
│                    Local Development                        │
├─────────────────────────────────────────────────────────────┤
│  Frontend (React)     ←──────→  Backend Services            │
│  localhost:3000                  ├─ Inventory  :5001        │
│                                  ├─ Orders     :5002        │
│                                  └─ Delivery   :5003        │
│                                                              │
│  MySQL Container                                             │
│  localhost:3306                                              │
│  └─ Direct volume mount: ./init.sql                         │
└─────────────────────────────────────────────────────────────┘
```

#### Target EKS Architecture
```
┌─────────────────────────────────────────────────────────────┐
│                      AWS Cloud                              │
├─────────────────────────────────────────────────────────────┤
│  Internet Gateway                                           │
│          │                                                  │
│  Application Load Balancer (ALB)                            │
│          │                                                  │
│  ┌───────────────── EKS Cluster ──────────────────┐         │
│  │  Frontend Service (ClusterIP)                  │         │
│  │  ├─ Frontend Pod(s) ←─ Ingress Controller      │         │
│  │  │                                             │         │
│  │  Backend Services (ClusterIP)                  │         │
│  │  ├─ Inventory Pods  (Auto-scaling 1-5)         │         │
│  │  ├─ Orders Pods     (Auto-scaling 1-5)         │         │
│  │  └─ Delivery Pods   (Auto-scaling 1-5)         │         │
│  │                                                │         │
│  │  Database Migration Job (One-time)             │         │
│  └────────────────────────────────────────────────┘         │
│                          │                                  │
│  ┌─────────────────────────────────────────────────┐        │
│  │            AWS RDS MySQL                        │        │
│  │  ├─ Multi-AZ for High Availability              │        │
│  │  ├─ Automated Backups                           │        │
│  │  └─ VPC Security Groups                         │        │
│  └─────────────────────────────────────────────────┘        │
└─────────────────────────────────────────────────────────────┘
```

### Database Migration Deep Dive

#### Problem Statement
Your current `init.sql` file creates the initial database schema and seeds data:
```sql
-- Example from your init.sql
CREATE TABLE products (
    id INT PRIMARY KEY AUTO_INCREMENT,
    name VARCHAR(255),
    price DECIMAL(10,2),
    stock INT
);

INSERT INTO products VALUES 
(1, 'Laptop', 999.99, 10),
(2, 'Mouse', 25.99, 50);
```

In Docker Compose, this works because:
1. MySQL container starts fresh every time
2. Volume mount directly injects the SQL file
3. `docker-entrypoint-initdb.d` automatically runs the script

#### EKS Challenge: RDS is External
```
❌ This WON'T work in EKS:
┌─────────────────┐    Mount Volume    ┌──────────────┐
│ Kubernetes Pod  │ ───────────────→   │ AWS RDS      │
│ (init.sql)      │                    │ (External)   │
└─────────────────┘                    └──────────────┘
```

#### Solution Options Explained

##### Option A: Application-Level Migration (Recommended)

**What are Flyway/Liquibase/Alembic?**
- **Third-party database migration tools** (not AWS services)
- **Flyway**: Java-based, SQL-focused
- **Liquibase**: XML/YAML/SQL, more advanced features
- **Alembic**: Python-based, used with SQLAlchemy

**How it works:**
```
1. Convert init.sql to migration files:
   V1__Create_tables.sql
   V2__Insert_initial_data.sql

2. Application startup process:
   ┌─────────────────┐
   │ App Container   │
   │ Starts          │
   └─────┬───────────┘
          │
   ┌──────▼──────────┐
   │ Migration Tool  │ ────────→ Check RDS for migration history
   │ (Flyway)        │ ────────→ Apply missing migrations
   └─────────────────┘ ────────→ Start application

3. Migration tracking table in RDS:
   CREATE TABLE flyway_schema_history (
       version VARCHAR(50) PRIMARY KEY,
       applied_on TIMESTAMP
   );
```

**Pros:**
- Version-controlled schema changes
- Incremental updates (no data loss)
- Environment agnostic
- CI/CD friendly

**Cons:**
- Requires learning migration tool
- Application startup dependency on database

##### Option B: Kubernetes Init Container

**What is an Init Container?**
- **Special container that runs BEFORE your main application**
- **Not the same as RDS** - it's a temporary pod that connects TO RDS
- **Runs once per pod startup**

**How it works:**
```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: inventory-service
spec:
  template:
    spec:
      initContainers:                    # Runs FIRST
      - name: db-migration
        image: mysql:8.0                 # MySQL client, not server
        command: 
        - /bin/bash
        - -c
        - |
          mysql -h $RDS_ENDPOINT -u $DB_USER -p$DB_PASSWORD << 'EOF'
          CREATE TABLE IF NOT EXISTS products (...);
          INSERT IGNORE INTO products VALUES (...);
          EOF
        env:
        - name: RDS_ENDPOINT
          value: "your-rds-instance.region.rds.amazonaws.com"
        - name: DB_USER
          valueFrom:
            secretKeyRef:
              name: db-credentials
              key: username
      containers:                       # Runs AFTER init container succeeds
      - name: inventory-app
        image: your-inventory-service
```

**Process Flow:**
```
Pod Creation Request
        │
   ┌────▼─────┐
   │ Init     │ ──────→ Connect to RDS
   │Container │ ──────→ Run SQL script
   │(MySQL    │ ──────→ Exit successfully
   │ client)  │
   └────┬─────┘
        │ Success
   ┌────▼─────┐
   │ Main App │ ──────→ Start inventory service
   │Container │
   └──────────┘
```

**Pros:**
- Simple to understand
- Kubernetes-native approach
- No application code changes

**Cons:**
- Runs on every pod restart
- Risk of data conflicts
- Not ideal for ongoing schema changes

### CI/CD and Data Protection Strategy

**Concern**: "If we re-seed the DB, whatever data exists will be eliminated"

**Solution**: Smart Migration Approach
```sql
-- ❌ Dangerous: Always inserts, creates duplicates
INSERT INTO products VALUES (1, 'Laptop', 999.99, 10);

-- ✅ Safe: Only insert if not exists
INSERT INTO products (id, name, price, stock) 
SELECT 1, 'Laptop', 999.99, 10
WHERE NOT EXISTS (SELECT 1 FROM products WHERE id = 1);

-- ✅ Even better: Use ON DUPLICATE KEY UPDATE
INSERT INTO products (id, name, price, stock) 
VALUES (1, 'Laptop', 999.99, 10)
ON DUPLICATE KEY UPDATE 
  name = VALUES(name), 
  price = VALUES(price);
```

**CI/CD Database Change Workflow:**
```
Developer pushes schema changes to Git
        │
   ┌────▼─────────────────────────────────┐
   │ GitHub Actions CI/CD Pipeline        │
   │                                      │
   │ 1. Build new application image       │
   │ 2. Push to ECR                       │
   │ 3. Update Kubernetes deployment      │
   │ 4. Init container runs migration     │
   │    - Checks current schema version   │
   │    - Applies only NEW changes        │
   │    - Preserves existing data         │
   │ 5. Start updated application         │
   └──────────────────────────────────────┘
```

### Advanced Service Discovery Implementation

#### Current State: Hardcoded URLs
```javascript
// frontend/src/components/ProductList.js
const fetchProducts = async () => {
  const response = await fetch('http://localhost:5001/api/products');
  // This won't work in Kubernetes!
};
```

#### Target State: Service Discovery

##### Step 1: Create Kubernetes Services (YAML files needed first)
```yaml
# inventory-service.yaml
apiVersion: v1
kind: Service
metadata:
  name: inventory-service        # This becomes the DNS name
spec:
  selector:
    app: inventory
  ports:
  - port: 80
    targetPort: 5001
  type: ClusterIP               # Internal only

---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: inventory-deployment
spec:
  replicas: 3                   # Multiple pods for scaling
  selector:
    matchLabels:
      app: inventory
  template:
    metadata:
      labels:
        app: inventory
    spec:
      containers:
      - name: inventory
        image: your-ecr-repo/inventory:latest
        ports:
        - containerPort: 5001
```

##### Step 2: Update Frontend Code (After YAML is working)
```javascript
// Environment-based configuration
const getAPIEndpoints = () => {
  if (process.env.NODE_ENV === 'production') {
    return {
      inventory: 'http://inventory-service/api',    // Kubernetes DNS
      orders: 'http://orders-service/api',
      delivery: 'http://delivery-service/api'
    };
  } else {
    return {
      inventory: 'http://localhost:5001/api',       // Local development
      orders: 'http://localhost:5002/api',
      delivery: 'http://localhost:5003/api'
    };
  }
};

const API_ENDPOINTS = getAPIEndpoints();

// Usage
const fetchProducts = async () => {
  const response = await fetch(`${API_ENDPOINTS.inventory}/products`);
};
```

##### Step 3: Magic of Load Balancing
```
Frontend Request: http://inventory-service/api/products
                          │
                 ┌────────▼────────┐
                 │ Kubernetes      │
                 │ Service         │ ←─ DNS resolves to service IP
                 │ (inventory-     │
                 │  service)       │
                 └────────┬────────┘
                          │ Load balances between pods
        ┌─────────────────┼─────────────────┐
        │                 │                 │
   ┌────▼─────┐    ┌─────▼─────┐    ┌─────▼─────┐
   │Pod 1     │    │Pod 2      │    │Pod 3      │
   │inventory │    │inventory  │    │inventory  │
   │:5001     │    │:5001      │    │:5001      │
   └──────────┘    └───────────┘    └───────────┘
```

### Detailed Migration Process

#### Phase 1: Infrastructure Preparation
```
Week 3 Tasks:
┌─────────────────────────────────────────────────────────┐
│ 1. Deploy VPC (vpc.yml)                                 │
│    ├─ Create public/private subnets                     │
│    ├─ Configure route tables                            │
│    └─ Setup NAT gateways                                │
│                                                         │
│ 2. Deploy EKS Cluster (eks-cluster.yml)                 │
│    ├─ Create EKS control plane                          │
│    ├─ Configure IAM roles                               │
│    └─ Setup cluster security groups                     │
│                                                         │
│ 3. Deploy Node Groups (eks-nodegroups.yml)              │
│    ├─ Launch worker nodes                               │
│    ├─ Configure auto-scaling                            │
│    └─ Setup node IAM policies                           │
│                                                         │
│ 4. Deploy RDS Database (db.yml)                         │
│    ├─ Create MySQL instance                             │
│    ├─ Configure security groups                         │
│    └─ Setup automated backups                           │
│                                                         │
│ 5. Deploy ECR Repositories (ecr-repos.yml)              │
│    ├─ Create container registries                       │
│    └─ Configure push permissions                        │
│                                                         │
│ 6. Deploy EKS Add-ons (eks-addons.yml)                  │
│    ├─ AWS Load Balancer Controller                      │
│    ├─ EBS CSI Driver                                    │
│    └─ CoreDNS configuration                             │
└─────────────────────────────────────────────────────────┘

Expected Output: Fully functional EKS cluster ready for applications
```

#### Phase 2: Application Migration
```
Week 4 Tasks:
┌─────────────────────────────────────────────────────────┐
│ 1. Database Setup                                       │
│    ├─ Connect to RDS endpoint                           │
│    ├─ Convert init.sql to migration format              │
│    ├─ Test database connection from local machine       │
│    └─ Create database migration strategy                │
│                                                         │
│ 2. Container Image Preparation                          │
│    ├─ Build Docker images locally                       │
│    ├─ Tag images for ECR                                │
│    ├─ Push images to ECR repositories                   │
│    └─ Test image pulls from EKS                         │
│                                                         │
│ 3. Kubernetes Manifest Creation                         │
│    ├─ Write Deployment YAML files                       │
│    ├─ Write Service YAML files                          │
│    ├─ Write ConfigMap YAML files                        │
│    ├─ Write Secret YAML files                           │
│    └─ Write Ingress YAML files                          │
│                                                         │
│ 4. Application Code Updates                             │
│    ├─ Update frontend API endpoints                     │
│    ├─ Update database connection strings                │
│    ├─ Add environment variable handling                 │
│    └─ Test service-to-service communication             │
│                                                         │
│ 5. Deploy and Test                                      │
│    ├─ Deploy backend services first                     │
│    ├─ Deploy frontend service                           │
│    ├─ Configure ingress for external access             │
│    └─ End-to-end testing                                │
└─────────────────────────────────────────────────────────┘

Expected Output: Working application accessible via ALB URL
```

#### Phase 3: Production Readiness
```
Week 5 Tasks:
┌─────────────────────────────────────────────────────────┐
│ 1. CI/CD Pipeline Implementation                        │
│    ├─ GitHub Actions workflow setup                     │
│    ├─ Automated building and pushing to ECR             │
│    ├─ Automated deployment to EKS                       │
│    └─ Environment-specific configurations               │
│                                                         │
│ 2. Monitoring and Logging                               │
│    ├─ Deploy Prometheus for metrics                     │
│    ├─ Deploy Grafana for dashboards                     │
│    ├─ Configure CloudWatch integration                  │
│    └─ Setup alerting rules                              │
│                                                         │
│ 3. Security Implementation                              │
│    ├─ Implement RBAC policies                           │
│    ├─ Configure network policies                        │
│    ├─ Setup secrets management                          │
│    └─ Security scanning integration                     │
│                                                         │
│ 4. Performance Optimization                             │
│    ├─ Configure Horizontal Pod Autoscaler               │
│    ├─ Setup resource requests and limits                │
│    ├─ Implement health checks                           │
│    └─ Configure rolling update strategy                 │
│                                                         │
│ 5. Documentation and Demo Preparation                   │
│    ├─ Architecture documentation                        │
│    ├─ Deployment runbook                                │
│    ├─ Demo script preparation                           │
│    └─ Troubleshooting guide                             │
└─────────────────────────────────────────────────────────┘

Expected Output: Production-ready, monitored, secure application
```

### Risk Management & Data Protection

#### Database Migration Risks
```
Risk: Data Loss during Migration
Mitigation:
├─ Create RDS snapshot before any changes
├─ Use conditional SQL statements (INSERT IGNORE, ON DUPLICATE KEY)
├─ Test migration on copy of production data
└─ Implement rollback procedures

Risk: Application Downtime
Mitigation:
├─ Blue-Green deployment strategy
├─ Rolling updates for pods
├─ Health check probes
└─ Circuit breaker patterns

Risk: Service Discovery Failures
Mitigation:
├─ Gradual migration (one service at a time)
├─ Fallback to direct IP addressing
├─ Comprehensive testing in staging environment
└─ DNS caching considerations
```

#### Rollback Strategy
```
If Migration Fails:
1. Immediate: Scale down EKS deployments
2. Restore: Switch DNS back to old environment
3. Data: Restore RDS from snapshot if needed
4. Debug: Analyze logs and fix issues
5. Retry: Test fix in staging before retry
```

### Timeline and Dependencies

#### Critical Path
```
CloudFormation Infrastructure → EKS Ready → Database Migration → 
Application Deployment → Service Discovery → External Access → 
CI/CD → Monitoring → Security → Production Ready
```

#### Dependency Map
```
┌─────────────────┐
│ VPC             │
└────────┬────────┘
         │
┌────────▼────────┐    ┌─────────────────┐
│ EKS Cluster     │    │ RDS Database    │
└────────┬────────┘    └─────────┬───────┘
         │                       │
┌────────▼────────┐              │
│ Node Groups     │              │
└────────┬────────┘              │
         │                       │
┌────────▼────────┐              │
│ ECR Repos       │              │
└────────┬────────┘              │
         │                       │
┌────────▼────────┐    ┌─────────▼───────┐
│ Container Images│    │ Database Setup  │
└────────┬────────┘    └─────────┬───────┘
         │                       │
         └───────┬───────────────┘
                 │
        ┌────────▼────────┐
        │ App Deployment  │
        └────────┬────────┘
                 │
        ┌────────▼────────┐
        │ Service Config  │
        └────────┬────────┘
                 │
        ┌────────▼────────┐
        │ Ingress Setup   │
        └─────────────────┘
```

---

**Remember**: The goal is not just to deploy the application, but to demonstrate understanding of cloud-native principles, scalability, and production-ready practices. Each component should showcase different aspects of modern cloud architecture.