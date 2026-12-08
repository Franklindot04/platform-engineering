#!/usr/bin/env bash
# Create a new service in services/<name> from templates/go-service.
# Usage: scripts/new-service.sh <name>, where name is a lowercase DNS label.

set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
template="$root/templates/go-service"

if [[ $# -ne 1 ]]; then
  echo "usage: scripts/new-service.sh <name>" >&2
  exit 1
fi

name="$1"

# A DNS label: lowercase letters, digits and hyphens, at most 63 characters,
# starting and ending with a letter or digit.
if [[ ${#name} -gt 63 || ! "$name" =~ ^[a-z0-9]([a-z0-9-]*[a-z0-9])?$ ]]; then
  echo "error: $name is not a lowercase DNS label (a-z, 0-9 and -, at most 63 characters)" >&2
  exit 1
fi

target="$root/services/$name"
if [[ -e "$target" ]]; then
  echo "error: services/$name already exists" >&2
  exit 1
fi

if [[ ! -d "$template" ]]; then
  echo "error: template not found at templates/go-service" >&2
  exit 1
fi

mkdir -p "$root/services"
cp -R "$template" "$target"

# Set the module path first, then the remaining uses of the template name.
# The portal action platform:service:rename runs the same two replacements, see docs/portal.md.
for file in go.mod main.go README.md catalog-info.yaml chart/Chart.yaml chart/values.yaml; do
  path="$target/$file"
  sed -e "s|templates/go-service|services/$name|g" -e "s|go-service|$name|g" "$path" >"$path.tmp"
  mv "$path.tmp" "$path"
done

cat <<NEXT
created services/$name

Next steps:
1. Test it: cd services/$name && go vet ./... && go test ./...
2. Build the image and load it into the cluster: scripts/load-image.sh $name
3. Deploy it: add an Application in gitops/apps/$name.yaml and list it in gitops/apps/kustomization.yaml. See docs/templates.md.
4. Add services/$name to the matrix in .github/workflows/services.yml.
NEXT
