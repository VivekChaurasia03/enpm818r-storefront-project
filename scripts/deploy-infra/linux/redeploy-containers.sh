cd /opt/enpm818r-storefront-project/
git pull
#docker builder prune --all
DELIVERY_ECR=$(aws ssm get-parameter --name /storefront/delivery-service-ecr-repo-uri --query 'Parameter.Value' --output text)
(cd storefront/backend/delivery-service && docker build --no-cache -t $DELIVERY_ECR:latest .)
./scripts/build-and-push.sh
git restore storefront/k8s/deployments.yaml
./scripts/update-manifests.sh
#kubectl delete -f storefront/k8s/deployments.yaml
#kubectl delete -f storefront/k8s/services.yaml
kubectl apply -f storefront/k8s/services.yaml
kubectl apply -f storefront/k8s/deployments.yaml
kubectl get pods

#kubectl run curl-test --image=curlimages/curl:latest --restart=Never -it --rm -- sh -c "curl http://delivery-service/api/delivery"
# kubectl run curl-test2 --image=curlimages/curl:latest --restart=Never -it --rm -- sh -c "curl http://delivery-service/api/deliveries"

#for port forwarding
#aws ssm start-session \
#  --target i-0511522bb24db0624 \
#  --document-name AWS-StartPortForwardingSession \
#  --parameters '{"portNumber":["9090"], "localPortNumber":["9090"]}'

#sh-5.2$ kubectl get secret prometheus-grafana -n monitoring -o jsonpath="{.data.admin-password}" | base64 --decode
#     aVhzhB9Tbus3OOAI5jMpPIpG0aEfZ3GVbGJfpdx4