# Kubernetes Deployment Guide

## Service Discovery Migration Complete ✅

### Changes Made:
1. **nginx.conf**: Removed ports from proxy_pass directives
2. **docker-compose.yml**: Updated service URLs (no ports)
3. **Created Kubernetes manifests**: services.yaml, deployments.yaml, ingress.yaml

### Files Ready for Deployment:
- `services.yaml` - ClusterIP services for DNS discovery
- `deployments.yaml` - Pod deployments with environment variables  
- `ingress.yaml` - AWS ALB for external access

## Deployment Order

### For Testing (Docker Compose)
```bash
# Test the port-less configuration
cd storefront
docker-compose down
docker-compose up -d

# Verify services can communicate without hardcoded ports
curl http://localhost:3000
```

### For Kubernetes Deployment

1. **Deploy Secrets** (Your teammate will create these with real values)
   ```bash
   kubectl apply -f k8s/secrets-template.yaml
   ```

2. **Deploy Services** (Creates DNS entries)
   ```bash
   kubectl apply -f k8s/services.yaml
   ```

3. **Deploy Applications** (Update ECR image URLs first)
   ```bash
   # Edit deployments.yaml to use your ECR repository URLs
   kubectl apply -f k8s/deployments.yaml
   ```

4. **Deploy Ingress** (Creates AWS ALB)
   ```bash
   kubectl apply -f k8s/ingress.yaml
   ```

## Pre-Deployment Checklist

### Before deploying to Kubernetes:
- [ ] Update ECR image URLs in `deployments.yaml`
- [ ] Create actual secrets from AWS Secrets Manager
- [ ] Verify EKS cluster is running
- [ ] Ensure AWS Load Balancer Controller is installed
- [ ] Update domain name in `ingress.yaml`

## Service Discovery Verification

### In Kubernetes:
```bash
# Check services are created
kubectl get services

# Verify DNS resolution works
kubectl run -it --rm debug --image=busybox --restart=Never -- nslookup inventory-service

# Test service connectivity
kubectl run -it --rm curl --image=curlimages/curl --restart=Never -- curl http://inventory-service/api/health
```

### Expected Service Endpoints:
- Frontend: `http://frontend-service` (port 80)
- Inventory: `http://inventory-service` (port 80 → 5002)
- Orders: `http://orders-service` (port 80 → 5001)  
- Delivery: `http://delivery-service` (port 80 → 5003)

## Environment Variables Updated

### Inter-service URLs (no more hardcoded ports):
```yaml
env:
- name: INVENTORY_SERVICE_URL
  value: "http://inventory-service/api"
- name: ORDERS_SERVICE_URL
  value: "http://orders-service/api"
- name: DELIVERY_SERVICE_URL
  value: "http://delivery-service/api"
```

### Database URL (will come from AWS Secrets Manager):
```yaml
env:
- name: DATABASE_URL
  valueFrom:
    secretKeyRef:
      name: db-credentials
      key: database-url
```

## Load Balancing Benefits

With this setup:
- Each service has 2 replicas by default
- Kubernetes automatically load balances requests across pods
- Services can scale independently (inventory can have 5 pods, orders can have 3, etc.)
- Zero-downtime deployments possible with rolling updates

## Health Checks Added

All services now include:
- **Liveness Probe**: Restart pod if service becomes unresponsive
- **Readiness Probe**: Don't send traffic until service is ready

## Next Steps

1. **Test locally** with updated docker-compose (no ports in service URLs)
2. **Wait for your teammate** to deploy AWS infrastructure
3. **Update ECR image URLs** in deployments.yaml
4. **Deploy to Kubernetes** following the order above
5. **Test end-to-end** functionality through ALB

## Rollback Plan

If service discovery fails in Kubernetes:
```bash
# Scale down all deployments
kubectl scale deployment --all --replicas=0

# Fall back to docker-compose
cd ../
docker-compose up -d
```