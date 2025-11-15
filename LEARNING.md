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

**Remember**: The goal is not just to deploy the application, but to demonstrate understanding of cloud-native principles, scalability, and production-ready practices. Each component should showcase different aspects of modern cloud architecture.