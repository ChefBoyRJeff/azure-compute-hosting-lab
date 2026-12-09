# Containers: Container Registry, Container Instances and Container Apps

[Back to the README](../../README.md)

Milestone M2, built and torn down on 11-02-2026 in East US. Evidence files `m2-*` are in [evidence](../evidence/).

## What I built

Codified in [`infra/m2.bicep`](../../infra/m2.bicep); app source in [`container/`](../../container/):

- Azure Container Registry Basic, admin user off; image built in the cloud with `az acr build` (no local Docker)
- Azure Container Instances pulling the private image with a user-assigned managed identity: first denied (no role), diagnosed as authorization, fixed with AcrPull on the registry only
- Azure Container Apps (Consumption, no log storage): private image via the same identity, ingress on 8080, revisions and an 80/20 traffic split (measured 80/20), HTTP concurrency scale rule (1 -> 3 replicas in under 20 s, back to 0 after about 5 minutes)
- Incident: a new revision failed activation because portal-written health probes still targeted port 80; the old revision kept serving. Root cause found by comparing probe configuration across revisions; fixed with a new revision.

## Evidence

| Evidence | Contents |
|---|---|
| `m2-00-preflight.txt` | Providers, region availability, Container Apps and ACI quota |
| `m2-01-acr.txt` | Registry settings, cloud build, image digest |
| `m2-02-identity-and-aci-pull.txt` | Denied pull, diagnosis, AcrPull fix, running container |
| `m2-03-container-apps.txt` | Environment, app, probe incident, traffic split |
| `m2-04-scale-rule.txt` | HTTP scale rule: scale out and scale to zero |
| `m2-05-whatif.txt` | What-if of `infra/m2.bicep` against the built resources, with review |
| `m2-06-teardown.txt` | Deletion and verification |
