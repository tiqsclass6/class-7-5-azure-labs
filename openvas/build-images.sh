#!/usr/bin/env bash
# Build the runner and MCP server images, push them to Artifact Registry, and
# write their tag to terraform/images.auto.tfvars (Git ignores it).
#
# Run after the first `terraform apply` (which creates the registry). Needs
# docker and gcloud. Tags are timestamps because the registry is immutable.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TF_DIR="$DIR/terraform"

base="$(terraform -chdir="$TF_DIR" output -raw image_base)"
registry="${base%%/*}"
tag="$(date -u +%Y%m%d-%H%M%S)"

gcloud auth configure-docker "$registry" --quiet

for name in runner mcp; do
  case "$name" in
    runner) ctx="$DIR/runner" ;;
    mcp)    ctx="$DIR/mcp_server" ;;
  esac
  echo "Building $base/$name:$tag"
  docker build --platform linux/amd64 -t "$base/$name:$tag" "$ctx"
  docker push "$base/$name:$tag"
done

printf 'runner_image_tag = "%s"\nmcp_image_tag    = "%s"\n' "$tag" "$tag" > "$TF_DIR/images.auto.tfvars"
echo "Wrote $TF_DIR/images.auto.tfvars (tag $tag). Set images_pushed = true and run terraform apply."
