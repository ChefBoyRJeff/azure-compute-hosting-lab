# Virtual Machine Scale Set

[Back to the README](../../README.md)

Milestone M3, built and torn down on 11-03-2026 in East US. Evidence files `m3-*` are in [evidence](../evidence/).

## What I built

Built in the portal, managed from the CLI (not codified in Bicep: see Limitations):

- Flexible scale set, Ubuntu 24.04, Trusted launch, B1s, Standard SSD, zones 1 and 3 (B1s is restricted in zone 2 for this subscription: `NotAvailableForSubscription`)
- No inbound ports: per-instance public IPs for outbound only (Flexible scale sets have no default outbound access), NIC NSG with only the default rules (`DenyAllInBound`); management through Run Command
- CPU autoscale (out > 60%, in < 25%, min 2 / max 3) with a planned failure that became a real investigation ([RCA-005](../rca/rca-005-vmss-autoscale-nondeterministic.md)): autoscale's own observed value differs from and lags the metrics chart; evaluation logs showed flapping protection
- Resize of one instance B1s -> B1ms in 33 s with a restart (memory 837 -> 1842 MB); the scale set model stayed B1s (mixed sizes in Flexible mode)
- Move of an SSH key resource to another resource group failed validation (`ResourceMoveNotSupported`): not every resource type can be moved; the batch moved nothing

## Evidence

| Evidence | Contents |
|---|---|
| `m3-00-preflight.txt` | Zone restriction for B1s, quota, prices |
| `m3-01-vmss.txt` | Scale set, instances by zone, resources |
| `m3-02-nsg-and-runcommand.txt` | Effective inbound rules, Run Command, outbound check |
| `m3-03-autoscale-no-scaleout.txt` | Run 1: unexpected scale-out and investigation |
| `m3-04-autoscale-repeat-with-logs.txt` | Run 2: no scale-out; diagnostic logs |
| `m3-05-autoscale-distributed-load.txt` | Fix demo, evaluation logs, flapping protection |
| `m3-06-resize.txt` | Resize with before/after from inside the VM |
| `m3-07-move.txt` | Failed move and why |
| `m3-08-teardown.txt` | Deletion and verification |
