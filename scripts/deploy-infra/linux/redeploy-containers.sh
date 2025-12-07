docker builder prune --all
./scripts/build-and-push.sh
git restore storefront/k8s/deployments.yaml
./scripts/update-manifests.sh
kubectl delete -f storefront/k8s/deployments.yaml
kubectl delete -f storefront/k8s/services.yaml
kubectl apply -f storefront/k8s/services.yaml
kubectl apply -f storefront/k8s/deployments.yaml
kubectl get pods