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
