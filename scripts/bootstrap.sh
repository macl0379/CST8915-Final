#!/usr/bin/env bash
# Build-only Actions runs must have succeeded in all six repos first.
set -euo pipefail
: "${DOCKERHUB_USERNAME:?Export your Docker Hub username}"
: "${GITHUB_OWNER:=macl0379}"
: "${BRANCH:=final-project}"
mkdir -p 'Deployment Files/rendered'
kubectl apply -f 'Deployment Files/00-namespace.yaml'
kubectl apply -f 'Deployment Files/01-configmaps.yaml'
bash scripts/k8s-secrets.sh
for component in product-service order-service makeline-service analytics-service store-front store-admin; do
  repo="$component-L8"
  [ "$component" = analytics-service ] && repo=analytics-service
  sha=$(gh run list --repo "$GITHUB_OWNER/$repo" --branch "$BRANCH" --workflow build-deploy.yml --status success --limit 1 --json headSha --jq '.[0].headSha // empty')
  [[ "$sha" =~ ^[a-f0-9]{40}$ ]] || { echo "No successful build SHA for $repo" >&2; exit 1; }
  docker manifest inspect "$DOCKERHUB_USERNAME/$component:$sha" >/dev/null
  source_file=$(find 'Deployment Files' -maxdepth 1 -name "*-$component.yaml")
  sed -e "s/YOUR_DOCKERHUB_USERNAME/$DOCKERHUB_USERNAME/g" -e "s/YOUR_IMAGE_TAG/$sha/g" "$source_file" > "Deployment Files/rendered/$component.yaml"
done
# Service is first in each YAML; all services become resolvable as deployment starts.
kubectl apply -f 'Deployment Files/rendered'
for component in product-service order-service makeline-service analytics-service store-front store-admin; do
  kubectl -n bestbuy rollout status "deployment/$component" --timeout=600s
done
kubectl -n bestbuy get pods,services
