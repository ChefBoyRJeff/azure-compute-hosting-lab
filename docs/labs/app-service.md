# App Service

[Back to the README](../../README.md)

Milestone M1, built and torn down on 11-02-2026 in West US 3. Evidence files `m1-*` are in [evidence](../evidence/). Rebuild steps are in the [runbook](../runbooks/deploy-and-teardown.md).

## What I built

Built in the portal, then codified in [`infra/main.bicep`](../../infra/main.bicep):

- Linux App Service plan P0v3 (West US 3, after a 0-quota block in East US) and a PHP web app
- Staging slot with a slot-sticky setting, swap and rollback, and a warm-up health check that blocks a broken build from being swapped in
- Custom autoscale on CPU, observed scaling out under load and back in
- Scale up P0v3 -> P1v3 -> P0v3 with an availability probe (measured about 20-30 s of errors on a single instance)
- Access restrictions tested with a reserved documentation IP (403 on production, staging unaffected)
- HTTPS only, TLS 1.2, FTPS only, basic auth disabled (deployments use Microsoft Entra ID)

What-if against the portal build showed 0 real drift after two code fixes. A config export then found that the staging slot accepted plain HTTP; it was fixed through code and deployed with 0 failed production requests.

## Evidence

All files are in [`docs/evidence/`](../evidence/) and are sanitized (subscription IDs, GUIDs, hostnames, IPs, email).

| File | Contents |
|---|---|
| `m1-00-quota-block.txt` | App Service quota of 0 in East US: timeline and outcome |
| `m1-01` .. `m1-05` | Plan and app, first deploy, slots and swap, blocked broken swap, manual scale-out |
| `m1-06-autoscale.txt` | Autoscale rules, scale-out and scale-in timeline, activity log times |
| `m1-07-scale-up.txt` | Scale-up and scale-down availability probes; autoscale caller identity |
| `m1-08-access-restrictions.txt` | 200 -> 403 -> 200 test; load endpoint removal |
| `m1-09-config-export.txt` | Live configuration export before codification; findings F1 and F2 |
| `m1-10-whatif-portal-vs-code.txt` | What-if passes 1-4 with a review of every reported change |
| `m1-11-staging-https-fix.txt` | F1 fix: what-if, deploy with production probe, before/after HTTP checks |
| `m1-12-teardown.txt` | Deletion and verification (0 resources left) |
