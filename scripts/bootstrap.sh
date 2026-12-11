#!/usr/bin/env bash
# Run from CST8915-Final after six build/push jobs succeed.
set -euo pipefail

: "${DOCKERHUB_USERNAME:?Export your actual Docker Hub username}"
: "${GITHUB_OWNER:=macl0379}"
: "${BRANCH:=final-project}"
: "${ANALYTICS_REPO:=analytics-service}"
: "${EXPECTED_CONTEXT:=k8s-cst8915-cluster}"
: "${SKIP_SECRET_APPLY:=false}"

for cmd in gh docker kubectl python3; do
    command -v "$cmd" >/dev/null || { echo "Missing command: $cmd" >&2; exit 1; }
done

[ -f 'Deployment Files/00-namespace.yaml' ] &&
[ -f 'Deployment Files/01-configmaps.yaml' ] || {
    echo 'Run this script from CST8915-Final.' >&2
    exit 1
}
if [ "$SKIP_SECRET_APPLY" != true ]; then
    [ -f .env ] && [ -f scripts/k8s-secrets.sh ] || {
        echo 'Missing central .env or scripts/k8s-secrets.sh.' >&2
        exit 1
    }
fi
context=$(kubectl config current-context)
[ "$context" = "$EXPECTED_CONTEXT" ] || {
    echo "Wrong kubectl context: $context (expected $EXPECTED_CONTEXT)" >&2
    exit 1
}
kubectl get nodes
gh auth status

# Work in the existing gitignored directory. Never render or save live credentials here.
mkdir -p 'Deployment Files/rendered'
components='product-service order-service makeline-service analytics-service store-front store-admin'

# Prepare and verify every image before making any cluster changes.
for component in $components; do
    repo="$component-L8"
    if [ "$component" = analytics-service ]; then
        repo="$ANALYTICS_REPO"
    fi
    full="$GITHUB_OWNER/$repo"
    echo "Checking $full"

    # Filter by display name, not workflow filename; works with .yaml/.yml
    # and workflows stored on final-project but absent from the default branch.
    run_id=$(gh run list --repo "$full" --branch "$BRANCH" \
        --status success --limit 50 --json databaseId,workflowName \
        --jq '[.[] | select(.workflowName == "Build and deploy")][0].databaseId // empty')
    [[ "$run_id" =~ ^[0-9]+$ ]] || { echo "No successful Build and deploy run for $full" >&2; exit 1; }

    sha=$(gh run view "$run_id" --repo "$full" --json headSha --jq .headSha)
    [[ "$sha" =~ ^[a-f0-9]{40}$ ]] || { echo "Invalid commit SHA for $full" >&2; exit 1; }

    build_ok=$(gh run view "$run_id" --repo "$full" --json jobs \
        --jq 'any(.jobs[]; .name == "build" and .conclusion == "success")')
    [ "$build_ok" = true ] || { echo "Build job did not succeed for $full (run $run_id)" >&2; exit 1; }

    image="docker.io/$DOCKERHUB_USERNAME/$component:$sha"
    docker manifest inspect "$image" >/dev/null || {
        echo "Image missing or inaccessible: $image" >&2; exit 1;
    }
    echo "  Run $run_id -> $image"

    # Exactly one source manifest per service; support both YAML extensions.
    set -- "Deployment Files/"*-"$component".yaml "Deployment Files/"*-"$component".yml
    source_file=''
    for candidate in "$@"; do
        if [ -f "$candidate" ]; then
            [ -z "$source_file" ] || { echo "Multiple manifests for $component" >&2; exit 1; }
            source_file="$candidate"
        fi
    done
    [ -n "$source_file" ] || { echo "Missing manifest for $component" >&2; exit 1; }

    # Replace only the application's image line; preserve all other settings.
    python3 - "$source_file" "Deployment Files/rendered/$component.yaml" "$component" "$image" <<'PY'
from pathlib import Path
import re
import sys
source, target, component, image = sys.argv[1:]
text = Path(source).read_text()
pattern = rf"^([ \t]*image:[ \t]*)(?:[\"']?)(?:docker\.io/)?[^/\s]+/{re.escape(component)}:[^\s\"']+(?:[\"']?)([ \t]*(?:#.*)?)$"
result, count = re.subn(pattern, lambda m: m.group(1) + image + m.group(2), text, flags=re.M)
if count != 1:
    raise SystemExit(f"Expected exactly one image for {component} in {source}")
Path(target).write_text(result)
PY
done

# Apply namespace, configuration, and managed service credentials.
kubectl apply -f 'Deployment Files/00-namespace.yaml'
kubectl apply -f 'Deployment Files/01-configmaps.yaml'
if [ "$SKIP_SECRET_APPLY" = true ]; then
    kubectl -n bestbuy get secret product-secret order-secret makeline-secret analytics-secret -o name
else
    bash scripts/k8s-secrets.sh
fi

# Apply only the six just-rendered manifests, not leftover files.
for component in $components; do
    kubectl apply -f "Deployment Files/rendered/$component.yaml"
done

# Check every rollout, reporting failures instead of stopping after the first.
failed=0
for component in $components; do
    echo "Checking rollout: $component"
    if ! kubectl -n bestbuy rollout status "deployment/$component" --timeout=600s; then
        failed=1
    fi
done

kubectl -n bestbuy get deployments,pods,services
kubectl -n bestbuy get deployments \
    -o custom-columns='SERVICE:.metadata.name,IMAGE:.spec.template.spec.containers[*].image'
if [ "$failed" -ne 0 ]; then
    echo 'One or more rollouts failed. Inspect pod logs and events before enabling deployment.' >&2
    exit 1
fi
echo 'All six initial deployments rolled out successfully.'