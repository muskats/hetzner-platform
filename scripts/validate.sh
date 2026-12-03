#!/usr/bin/env bash
# Validates the manifests and every kustomize overlay against the Kubernetes
# and Flux schemas. Needs kubeconform, kubectl (or kustomize), curl and tar.
set -o errexit -o nounset -o pipefail

cd "$(dirname "$0")/.."

schemas=${FLUX_SCHEMAS:-/tmp/flux-crd-schemas}
kubeconform_flags=(-strict -ignore-missing-schemas -summary
  -schema-location default -schema-location "$schemas")

if [[ ! -d $schemas/master-standalone-strict ]]; then
  echo "downloading flux CRD schemas"
  mkdir -p "$schemas/master-standalone-strict"
  curl -sSfL https://github.com/fluxcd/flux2/releases/latest/download/crd-schemas.tar.gz |
    tar zxf - -C "$schemas/master-standalone-strict"
fi

if command -v kustomize >/dev/null; then
  build() { kustomize build "$1"; }
else
  build() { kubectl kustomize "$1"; }
fi

echo "validating manifests"
# kustomization.yaml files are kustomize config, not cluster objects
find . -path ./.git -prune -o -type f -name '*.yaml' ! -name kustomization.yaml \
  ! -path './.github/*' ! -name '.sops.yaml' -print0 |
  xargs -0 kubeconform "${kubeconform_flags[@]}"

echo "validating overlays"
find . -path ./.git -prune -o -type f -name kustomization.yaml -print |
  while read -r file; do
    dir=$(dirname "$file")
    echo "  $dir"
    build "$dir" | kubeconform "${kubeconform_flags[@]}"
  done
