# Hetzner Platform

GitOps repository for the Hetzner K3s cluster.

This repository owns cluster overlays, Flux bootstrap manifests, and application workloads. The infrastructure repository owns provisioning, node bootstrap, and the initial cluster bring-up.

---

## Overview

- Defines the Flux sync target for the Hetzner K3s cluster
- Manages cluster-level Kustomizations
- Manages cluster add-ons (`infrastructure`) and application workloads (`apps`) through Flux
- Demonstrates Helm-based application delivery with `podinfo`
- Runs [heraion](https://github.com/muskats/heraion) against Trivy Operator findings

The current cluster overlay is:

- `./clusters/hetzner-k3s`

Flux tracks:

- path: `./clusters/hetzner-k3s`

---

## Bootstrap Flow

1. The cluster is provisioned by the infrastructure repository.
2. Flux is bootstrapped into the cluster.
3. Flux syncs this repository.
4. Flux applies the cluster overlay under `./clusters/hetzner-k3s`.
5. The overlay reconciles `infrastructure` first, then `apps` (`apps` has `dependsOn: infrastructure`).

This repository is the source of truth for day-2 cluster state.

---

## Scope

This repository manages:

- Cluster overlays
- Flux bootstrap resources
- Application `Kustomization` resources
- Helm repositories and Helm releases

This repository does **not** manage:

- Hetzner Cloud infrastructure
- Node bootstrap
- Tailscale enrollment
- Secret material committed to Git

Those belong in the separate infrastructure repository or in a secret management system.

---

## Repository Layout

```text
.
├── apps
│   ├── kustomization.yaml
│   ├── heraion
│   │   ├── helmrelease.yaml
│   │   ├── kustomization.yaml
│   │   ├── namespace.yaml
│   │   └── ocirepository.yaml
│   └── podinfo
│       ├── helmrelease.yaml
│       ├── helmrepository.yaml
│       ├── kustomization.yaml
│       └── namespace.yaml
├── clusters
│   └── hetzner-k3s
│       ├── apps.yaml
│       ├── flux-system
│       │   ├── gotk-components.yaml
│       │   ├── gotk-sync.yaml
│       │   └── kustomization.yaml
│       ├── infrastructure.yaml
│       └── kustomization.yaml
├── infrastructure
│   ├── kustomization.yaml
│   └── trivy-operator
│       ├── helmrelease.yaml
│       ├── helmrepository.yaml
│       ├── kustomization.yaml
│       └── namespace.yaml
├── scripts
│   └── validate.sh
└── renovate.json
```

`gotk-components.yaml` and `gotk-sync.yaml` are empty placeholders until `flux bootstrap` writes them.

---

## heraion

heraion runs the `trivy-remediate` playbook on a schedule. It reads the `VulnerabilityReports`
from Trivy Operator and proposes image bumps as pull requests to the repos listed in
`apps/heraion/helmrelease.yaml`.

It starts with `mode: safe` and `dryRun: true`, so proposed PRs only show up in the Job logs.
Set `dryRun: false` once the diffs look right.

The credentials are not in git. Create the Secret before the first run:

```bash
kubectl create namespace heraion
kubectl -n heraion create secret generic heraion \
  --from-literal=llm-api-key=sk-... \
  --from-literal=git-token=github_pat_...
```

The git token needs read/write access to contents and pull requests on those repos.

Check a run:

```bash
kubectl -n heraion create job --from=cronjob/heraion-trivy-remediate manual-run
kubectl -n heraion logs -f job/manual-run
```

`OCIRepository` with `chartRef` needs Flux 2.6 or newer.

---

## Validation

### Repository
Run after changes (needs `kubeconform` and `kubectl` or `kustomize`):

```bash
./scripts/validate.sh
```

It checks every manifest and every kustomize overlay against the Kubernetes and Flux schemas.
The same script runs in CI on pushes and pull requests.

### Cluster
Run against the cluster:

```bash
flux check
flux get sources all -A
flux get kustomizations -A
flux get helmreleases -A
kubectl get pods -A
```

Pass criteria:

- Flux components are healthy
- the `infrastructure` and `apps` Kustomizations are `Ready=True`
- every `HelmRelease` is `Ready=True`
- the `podinfo` and `trivy-operator` workloads are running

---

## Updates

Chart versions are pinned. [Renovate](https://docs.renovatebot.com/) opens PRs for new chart
versions, GitHub Actions and the kubeconform version used in CI, once the Renovate app is
enabled for this repository.

---

## Notes

- Flux is the day-2 reconciliation mechanism.
- `podinfo` is the sample workload in this repository.
- If a `HelmRelease` fails with a missing chart version, its version pin is stale.

---

## Releases

Tag a commit on `main` with `vX.Y.Z` and push the tag. The release workflow validates the
manifests again and publishes a GitHub release with generated notes.

```bash
git tag -a v0.2.0 -m v0.2.0
git push origin v0.2.0
```
