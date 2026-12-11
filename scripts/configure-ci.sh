dirs=()
clients=()
manifests=()
echo "Checking local branches, GitHub repositories, Azure identities and Kubernetes templates..."
for i in "${!components[@]}"; do
  component="${components[$i]}"
  repo="${repos[$i]}"
  dir="$SERVICE_ROOT/$component"
  if [ ! -f "$dir/.github/workflows/build-deploy.yml" ]; then
    dir="$SERVICE_ROOT/$repo"
  fi
  [ -f "$dir/.github/workflows/build-deploy.yml" ] || { echo "Workflow missing for $component under $SERVICE_ROOT" >&2; exit 1; }
  [ "$(git -C "$dir" branch --show-current)" = final-project ] || { echo "Switch $dir to final-project first." >&2; exit 1; }
  origin=$(git -C "$dir" remote get-url origin)
  case "$origin" in
    "https://github.com/$GITHUB_OWNER/$repo"|    "https://github.com/$GITHUB_OWNER/$repo.git"|    "git@github.com:$GITHUB_OWNER/$repo.git"|    "git@github.com:$GITHUB_OWNER/$repo"|    "ssh://git@github.com/$GITHUB_OWNER/$repo.git") ;;
    *) echo "Unexpected origin for $dir: $origin (expected $GITHUB_OWNER/$repo)" >&2; exit 1;;
  esac
  gh repo view "$GITHUB_OWNER/$repo" --json nameWithOwner --jq .nameWithOwner >/dev/null
  client=$(az identity show -g "$IDENTITY_RESOURCE_GROUP" -n "ci-$component" --query clientId -o tsv)
  [[ "$client" =~ ^[a-fA-F0-9-]{36}$ ]] || { echo "Invalid Client ID for ci-$component" >&2; exit 1; }
  # The guide uses exactly one source manifest per component, not rendered files.
  files=("Deployment Files/"*-"$component".yaml)
  [ "${#files[@]}" -eq 1 ] && [ -f "${files[0]}" ] || { echo "Expected one source manifest for $component" >&2; exit 1; }
  dirs+=("$dir")
  clients+=("$client")
  manifests+=("${files[0]}")
  echo "  $component -> $GITHUB_OWNER/$repo"
done

# Local changes are validated first, then applied only after GitHub configuration succeeds.
# Preserve all other workflow steps, including tests, OIDC and the deployment command.
patch_files() {
  local mode="$1"
  for i in "${!components[@]}"; do
    python3 - "$mode" "${dirs[$i]}/.github/workflows/build-deploy.yml" "${manifests[$i]}" "${components[$i]}" "$DOCKERHUB_USERNAME" <<'PY'
import pathlib, re, sys
mode, workflow, manifest, component, username = sys.argv[1:]
w, m = pathlib.Path(workflow), pathlib.Path(manifest)
old = w.read_text()
# Recognize the guide's old/new credential names, irrespective of vars/secrets.
aliases = {
    'DOCKERHUB_USERNAME': 'secrets.DOCKER_USER',
    'DOCKERHUB_USER': 'secrets.DOCKER_USER',
    'DOCKER_USER': 'secrets.DOCKER_USER',
    'DOCKERHUB_PASSWORD': 'secrets.DOCKER_PASSWORD',
    'DOCKERHUB_TOKEN': 'secrets.DOCKER_PASSWORD',
    'DOCKER_PASSWORD': 'secrets.DOCKER_PASSWORD',
    'DOCKER_TOKEN': 'secrets.DOCKER_PASSWORD',
    **{k:'secrets.'+k for k in ['AZURE_CLIENT_ID','AZURE_TENANT_ID','AZURE_SUBSCRIPTION_ID']},
    **{k:'vars.'+k for k in ['AKS_RESOURCE_GROUP','AKS_CLUSTER_NAME','AKS_NAMESPACE','ENABLE_DEPLOYMENT']},
}
def fix_expr(match):
    key = match.group(1)
    return '${{ '+aliases[key]+' }}' if key in aliases else match.group(0)
new = re.sub(r'\$\{\{\s*(?:secrets|vars)\.([A-Z_]+)\s*\}\}', fix_expr, old)
new, count = re.subn(r'^([ \t]*)IMAGE:[^\r\n]*$', lambda a: a.group(1)+'IMAGE: docker.io/${{ secrets.DOCKER_USER }}/'+component, new, flags=re.M)
if count != 1 or 'secrets.DOCKER_PASSWORD' not in new or '$GITHUB_SHA' not in new:
    raise SystemExit('Unexpected workflow layout; inspect manually: '+str(w))
# Keep an image tag placeholder so bootstrap renders the successful commit SHA.
source = m.read_text()
updated, count = re.subn(r'^([ \t]*image:[ \t]*)(?:["\']?)(?:docker\.io/)?[^/\s]+/'+re.escape(component)+r':[^\s"\']+(?:["\']?)([ \t]*(?:#.*)?)$',
                        lambda a: a.group(1)+'docker.io/'+username+'/'+component+':YOUR_IMAGE_TAG'+a.group(2),
                        source, flags=re.M)
if count != 1:
    raise SystemExit('Unexpected manifest image line; inspect manually: '+str(m))
if mode == 'apply':
    if new != old: w.write_text(new)
    if updated != source: m.write_text(updated)
PY
  done
}
patch_files check

if [ "$KEEP_DOCKER_SECRETS" = true ]; then
  echo "Keeping existing DOCKER_USER and DOCKER_PASSWORD; verifying names are present in all repos."
  for repo in "${repos[@]}"; do
    names=$(gh secret list --repo "$GITHUB_OWNER/$repo" --json name --jq '.[].name')
    grep -qx DOCKER_USER <<< "$names" && grep -qx DOCKER_PASSWORD <<< "$names" || {
      echo "Missing Docker secret in $repo. Rerun with KEEP_DOCKER_SECRETS=false." >&2; exit 1;
    }
  done
else
  read -r -s -p 'Docker Hub access token (not your account password): ' DOCKER_ACCESS_TOKEN </dev/tty
  printf '\n'
  [ -n "$DOCKER_ACCESS_TOKEN" ] || { echo 'Empty token; no changes made.' >&2; exit 1; }
fi

echo "Configuring six repositories. ENABLE_DEPLOYMENT=$ENABLE_DEPLOYMENT"
for i in "${!components[@]}"; do
  full="$GITHUB_OWNER/${repos[$i]}"
  echo "Configuring $full"
  if [ "$KEEP_DOCKER_SECRETS" != true ]; then
    printf '%s' "$DOCKERHUB_USERNAME" | gh secret set DOCKER_USER --repo "$full"
    printf '%s' "$DOCKER_ACCESS_TOKEN" | gh secret set DOCKER_PASSWORD --repo "$full"
  fi
  printf '%s' "${clients[$i]}" | gh secret set AZURE_CLIENT_ID --repo "$full"
  printf '%s' "$TENANT_ID" | gh secret set AZURE_TENANT_ID --repo "$full"
  printf '%s' "$SUBSCRIPTION_ID" | gh secret set AZURE_SUBSCRIPTION_ID --repo "$full"
  gh variable set AKS_RESOURCE_GROUP --repo "$full" --body "$AKS_RESOURCE_GROUP"
  gh variable set AKS_CLUSTER_NAME --repo "$full" --body "$AKS_CLUSTER_NAME"
  gh variable set AKS_NAMESPACE --repo "$full" --body "$AKS_NAMESPACE"
  gh variable set ENABLE_DEPLOYMENT --repo "$full" --body "$ENABLE_DEPLOYMENT"
done
unset DOCKER_ACCESS_TOKEN || true
patch_files apply
echo 'Updated local workflows and source manifests. No commits, pushes, or deployments performed.'
for i in "${!components[@]}"; do
  git -C "${dirs[$i]}" diff --stat -- .github/workflows/build-deploy.yml
done
git diff --stat -- 'Deployment Files'
echo 'Review changes, then commit/push each service workflow on final-project.'
echo 'Keep YOUR_IMAGE_TAG placeholders; bootstrap.sh renders successful SHA-tagged images.'
if [ "$ANALYTICS_REPO" != analytics-service ]; then
  echo 'NOTE: update the analytics-service repo mapping in scripts/bootstrap.sh to match ANALYTICS_REPO before bootstrap.'
fi
