# Azure Compute and App Hosting Lab

The main ways Azure runs workloads, built one at a time so I could learn when to choose each: App Service with deployment slots and autoscale, containers on Container Registry, Container Instances and Container Apps, a VM scale set across zones, and plain VMs in an availability set. I built each one in the portal first, wrote it in Bicep, used what-if to prove the code matched, and broke things on purpose to see how they fail. It's lab work in my own subscription, done while studying for AZ-104.

> **Status:** done and torn down. App Service and containers were built on 11-02-2026, the scale set on 11-03-2026 and the VM operations lab on 11-05-2026. Each lab was deleted the same day. A read-only check on 12-09-2026 found both resource groups gone and nothing from this lab left in the subscription. The whole project cost $0.38 ([check](docs/evidence/check-2026-12-09.txt)).

| Lab | Region | What it covered | Page |
|---|---|---|---|
| App Service | West US 3 | Slots and swaps, warm-up health check, autoscale, scale up, access restrictions, HTTPS-only fix through code | [App Service](docs/labs/app-service.md) |
| Containers | East US | Cloud build in Container Registry, Container Instances pulling with a managed identity, Container Apps revisions, traffic split and HTTP scaling | [Containers](docs/labs/containers.md) |
| VM scale set | East US | Flexible scale set in zones 1 and 3, no inbound ports, Run Command, CPU autoscale, resize, a failed resource move | [VM scale set](docs/labs/vm-scale-set.md) |
| Lab 6: VM operations | East US | Availability set placement, restart vs. redeploy, disk snapshot, expand and restore, encryption at host, a failed extension | [VM operations](docs/labs/vm-operations.md) |

## Architecture

```mermaid
flowchart LR
  user([Client / probes])
  subgraph M1[App Service - West US 3]
    plan[Plan P0v3 Linux + autoscale] --> prod[Web app: production]
    plan --> stg[Staging slot]
  end
  subgraph M2[Containers - East US]
    acr[(Container Registry Basic)]
    id[User-assigned identity<br/>AcrPull on the registry only]
    aci[Container Instances]
    cae[Container Apps env<br/>Consumption, no logs] --> ca[Container app<br/>revisions + HTTP scale rule]
    id -.pull.-> acr
    aci -.uses.-> id
    ca -.uses.-> id
  end
  subgraph M3[VM scale set - East US]
    vmss[Flexible scale set, B1s<br/>zones 1 and 3] --> nsg[NSG: no inbound rules]
    as[Autoscale on CPU] --> vmss
  end
  user --> prod & stg & ca & aci
  ops([Operator]) -.Run Command.-> vmss
```

Each lab ran on its own and was deleted before the next one. The Lab 6 diagram is on its [page](docs/labs/vm-operations.md).

## App Service

East US had 0 App Service quota for every tier I tried, so I built a P0v3 Linux plan in West US 3 and recorded the quota case. The staging slot has a slot-sticky setting and a warm-up health check, and a swap of a broken build was blocked because `/health.php` didn't return 200. Custom CPU autoscale scaled out in 5 min 40 s under load and back in afterward.

Scaling the plan up from P0v3 to P1v3 and back moved the app to new workers, and with one instance that meant about 20-30 seconds of errors each way: 3 of 90 probe requests failed going up and 4 of 90 coming down. The activity log said "Succeeded" in 1-2 seconds, which describes the configuration change, not whether the app stayed up ([RCA-001](docs/rca/rca-001-scale-up-outage.md)). A configuration export before I wrote the Bicep showed the staging slot accepted plain HTTP while production redirected. A slot has its own site configuration. I fixed it through code, and the deploy ran with a probe on production: 75 of 75 requests returned 200 ([RCA-002](docs/rca/rca-002-staging-slot-http.md)).

## Containers

I built the image in the cloud with `az acr build`, so no local Docker was needed. Container Instances pulled it with a user-assigned managed identity, and the first pull was denied. The identity authenticated fine but had no role on the registry, so the fix was AcrPull on the registry only ([RCA-003](docs/rca/rca-003-aci-acr-pull-denied.md)).

In Container Apps, an 80/20 traffic split between revisions measured 80/20, and an HTTP concurrency rule took the app from 1 to 3 replicas in under 20 seconds and back to 0 after about 5 minutes. When I switched to my own image on port 8080, the new revision failed activation and the old one kept serving. Fixing the ingress port and restarting the revision didn't help. Comparing the configuration of the two revisions did: the portal had written TCP probes on port 80 into the new revision, and probes belong to the revision while ingress belongs to the app ([RCA-004](docs/rca/rca-004-container-apps-probe-port.md)).

## VM scale set

The Flexible scale set runs in zones 1 and 3, because B1s is `NotAvailableForSubscription` in zone 2 on my subscription. It has no inbound ports, and I managed it with Run Command, which worked in 33 seconds.

The planned failure for autoscale turned into a real investigation. The rule scaled out when average CPU passed 60%, and I loaded only one of two instances, so the true average was about 50%. The first run scaled out anyway, and the second didn't. Autoscale acts on its own computed value (`ObservedMetricValue`), which lagged and differed from the metrics chart. The evaluation logs showed flapping protection projecting 24.46 × 3/2 = 36.69 before a scale-in. The real problem was undistributed load, not the threshold, and loading both instances gave a clean scale-out. Exactly why the first run's value reached 60 isn't determined, because the evaluation logs weren't flowing yet ([RCA-005](docs/rca/rca-005-vmss-autoscale-nondeterministic.md)). I also resized one instance from B1s to B1ms in 33 seconds and watched a resource move fail validation (`ResourceMoveNotSupported`).

## VM operations (Lab 6)

Two B1s VMs in an availability set landed in fault and update domains FD0/UD0 and FD1/UD1. Removing a VM from the set returned exit code 0 and changed nothing, and moving it to another set gave the real answer, `PropertyChangeNotAllowed`. From inside the VMs, a restart kept the same host and the temp disk. A redeploy moved to a new host and wiped the temp disk, and took about 1 min 41 s from request to boot.

I snapshotted a mounted data disk, expanded it online from 4 to 8 GiB (the guest needed a rescan, `growpart` and `resize2fs`), and restored the snapshot to the other VM with a matching checksum. Encryption at host needed the VM deallocated. A Custom Script Extension with a missing prerequisite failed while the VM still reported Succeeded and Running, and only the instance view had the stderr ([RCA-006](docs/rca/rca-006-custom-script-extension-failure.md)).

## VM move and App Service backup (AZ-104 gap session)
I moved a running VM, its disk and its NIC to another resource group without its VNet. It took 277 seconds, the VM didn't restart, and traffic kept flowing. I had expected the move to be refused. A B1 web app was backed up to a storage container and restored over a changed version: v1 was back 130 seconds after the restore started, app settings included. The first backup failed because `az` on Windows cut the SAS URL at its first `&` ([RCA-007](docs/rca/rca-007-az-cmd-ampersand.md)), and in teardown the moved VM's NIC survived its VM and blocked four other deletes ([RCA-008](docs/rca/rca-008-moved-vm-nic-left-behind.md)).

Details: [docs/labs/vm-move-and-app-backup.md](docs/labs/vm-move-and-app-backup.md).

## When to choose which

| Need | Choice | What I saw |
|---|---|---|
| Web app or API, deploy code, slots | App Service | Swaps with a warm-up check; autoscale in 5-6 minutes |
| One container on demand, billed per second | Container Instances | Created in seconds; no scaling or revisions |
| Containerized API that scales with requests, down to zero | Container Apps | 1 to 3 replicas in under 20 seconds, back to 0 after about 5 minutes; revision traffic split |
| A few named VMs that must not fail together, in one datacenter | Availability set | VMs in FD0/UD0 and FD1/UD1; the set can't be changed after creation |
| Full OS control, identical VMs, zones | VM scale set | I manage the OS, outbound access and load distribution myself |

## Code and what-if

App Service is in [`infra/main.bicep`](infra/main.bicep), containers in [`infra/m2.bicep`](infra/m2.bicep) and Lab 6 in [`infra/lab6/vms.bicep`](infra/lab6/vms.bicep). For each one, what-if against the portal build ended at 0 real drift, App Service after two code fixes. Lab 6's VNet from the VM wizard had default outbound access on. The fix through code (`defaultOutboundAccess: false`) only reached the VMs after a stop and start, and I tested outbound before and after from inside the VMs. The scale set isn't in Bicep. Rebuild steps are in the [runbook](docs/runbooks/deploy-and-teardown.md).

## Cost and security

The project cost $0.38 in actual charges (Cost Management, 10-01-2026 to 12-09-2026). App Service was $0.23 of that, VMs $0.06, storage and public IPs $0.03 each, and Container Registry $0.02. Container Apps showed no charge. A $5 budget watched the resource group until I deleted it on 12-08-2026.

App Service ran HTTPS only, TLS 1.2 and FTPS only, with basic auth disabled. The registry's admin user was off, and the pulls used a managed identity scoped to the registry. The scale set and Lab 6 VMs had no inbound ports. The Lab 6 disks the portal created allowed export (AllowAll), and I set them all to DenyAll. Evidence is sanitized for subscription IDs, GUIDs, hostnames, IPs and email.

## Repository layout

| Path | Contents |
|---|---|
| `infra/main.bicep`, `main.bicepparam` | App Service: plan, app, slot, settings, autoscale |
| `infra/m2.bicep`, `m2.bicepparam` | Containers: registry, identity and AcrPull, environment, container app |
| `infra/lab6/vms.bicep` | Lab 6: availability set, VNet, NSGs, NICs, data disk and two VMs |
| `infra/az104-gaps/webapp.bicep` | AZ-104 gap session: the B1 web app used for the backup and restore test |
| `infra/budget.bicep`, `budget.example.bicepparam` | $5 budget; the real alert email lives in a gitignored local file |
| `app/`, `container/` | The test web app (version, slot and instance; health check) and the container app (`/health`, `/slow`) |
| `docs/labs/` | One page per lab |
| `docs/rca/` | Eight root cause reports |
| `docs/runbooks/` | [Deploy and tear down](docs/runbooks/deploy-and-teardown.md) |
| `docs/` | The original [plan](docs/plan.md) and the [interview guide](docs/interview-guide.md) |
| `docs/evidence/` | Sanitized command output for every lab |

## Limitations

- The scale set isn't in Bicep. Lab 6's Bicep leaves out the snapshot, the restored disk, the extension and the auto-shutdown schedules on purpose.
- App Service ran in West US 3 because of the East US quota, and I didn't record the outcome of the quota request.
- Autoscale evaluation logs weren't flowing during the first two scale set runs, so the cause of run 1's value of 60 isn't determined.
- Each lab ran one or two instances for a few hours. Production would need Health check and two or more App Service instances, HTTP probes on Container Apps, and a load balancer in front of the scale set.
- The `EncryptionAtHost` feature that Lab 6 registered is still registered. It's free and does nothing until a VM uses it.

Everything ran in my own Azure subscription, and the test apps hold no real data.
