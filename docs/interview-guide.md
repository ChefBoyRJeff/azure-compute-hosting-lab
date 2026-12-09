# Interview guide

How I talk about this project in an interview. It's lab work in my own pay-as-you-go subscription, done while studying for AZ-104, so I call it hands-on lab experience, not production work. Every number here comes from [`evidence/`](evidence/) or a [root cause report](rca/).

## The 30-second version
I built each of Azure's main compute options for real (App Service, Container Instances, Container Apps, a VM scale set and VMs in an availability set), changed them safely, broke them on purpose, and wrote down when to choose which. The best story is an autoscale test that should have failed and didn't. Autoscale acts on its own computed value, which lagged the metrics chart, and the real problem was uneven load, not the threshold. Every lab was built in the portal, written in Bicep, checked with what-if and torn down. The whole project cost $0.38.

## 3-5 minute walkthrough
Problem (30 s). Teams often host web apps, batch jobs and APIs on the wrong platform. I wanted to build each option, see how it behaves when you change it or break it, and be able to say when I'd pick it.

App Service (60 s). A Linux plan with a staging slot, sticky settings, and swaps with a warm-up health check that blocked a broken build. Custom CPU autoscale, a measured scale-up, and access restrictions. East US had 0 App Service quota, so I built in West US 3 and recorded the quota case. A config export showed the staging slot accepted plain HTTP. I fixed it through code and deployed with a probe on production: 0 failed requests.

Containers (45 s). I built the image in Container Registry. Container Instances pulled it with a user-assigned identity, which was denied first because the identity had no role, and the fix was AcrPull on the registry only. In Container Apps I used a revision traffic split and an HTTP scale rule, and worked through a revision that failed activation because its probes were on the wrong port.

VM scale set (60 s). A Flexible scale set across zones 1 and 3 (zone 2 was restricted for B1s on my subscription), with no inbound ports, managed with Run Command. CPU autoscale with a planned failure that turned into a real investigation (RCA-005).

VM operations (45 s). Two VMs in an availability set. I compared restart with redeploy from inside the VM, did a full disk cycle, enabled encryption at host, and broke a Custom Script Extension on purpose.

Close (15 s). "Succeeded" in Azure describes the request, not the workload. I verify from outside every time.

## 10-minute deep dive (pick by audience)
| Minutes | Topic | Show |
|---|---|---|
| 0-4 | The autoscale investigation: `ObservedMetricValue`, evaluation logs, flapping protection, fixing the load instead of the threshold | [RCA-005](rca/rca-005-vmss-autoscale-nondeterministic.md), `m3-03` to `m3-05` |
| 4-6 | The Container Apps probe incident: two fixes that didn't work, then comparing revisions | [RCA-004](rca/rca-004-container-apps-probe-port.md) |
| 6-7 | Scale up vs. scale out on App Service, measured from outside | [RCA-001](rca/rca-001-scale-up-outage.md) |
| 7-9 | Restart vs. redeploy and "Succeeded isn't healthy" (Lab 6) | [VM operations](labs/vm-operations.md), [RCA-006](rca/rca-006-custom-script-extension-failure.md) |
| 9-10 | When to choose which, and what I'd change for production | README, below |

## Problems worth telling (situation, action, result)
| Story | What happened | What I did | Result |
|---|---|---|---|
| Autoscale that scaled out when it shouldn't | The rule was average CPU over 60%, and the true average was about 50%, but run 1 scaled out | Checked `ObservedMetricValue` and the evaluation logs instead of the chart; found flapping protection at 36.69 = 24.46 × 3/2 | The real issue was load on one instance; loading both gave a clean scale-out. Run 1's exact cause isn't determined ([RCA-005](rca/rca-005-vmss-autoscale-nondeterministic.md)) |
| Two fixes that didn't work | A new Container Apps revision failed activation; the old one kept serving | Changed the ingress port, restarted, then compared configuration between revisions | The portal had written probes on port 80 into the revision; a new revision with probes on 8080 was healthy ([RCA-004](rca/rca-004-container-apps-probe-port.md)) |
| "Succeeded" in 2 seconds | A plan tier change reported success in 1-2 s | Ran an availability probe during the change | 3 of 90 requests failed going up and 4 of 90 coming down; the app moved to new workers ([RCA-001](rca/rca-001-scale-up-outage.md)) |
| A slot that didn't match production | The staging slot accepted plain HTTP | Found it in a config export before writing Bicep; fixed it through code | 75 of 75 production requests returned 200 during the deploy; staging now redirects with 301 ([RCA-002](rca/rca-002-staging-slot-http.md)) |
| Authenticated, but not allowed | Container Instances couldn't pull from the registry | Worked through an elimination table: the identity was valid and enabled but had no role | AcrPull on the registry only ([RCA-003](rca/rca-003-aci-acr-pull-denied.md)) |
| A broken VM that looked healthy | A Custom Script Extension failed while the VM reported Succeeded and Running | Compared what each tool showed; the portal had the least detail and the instance view had the stderr | Fixed with an idempotent script ([RCA-006](rca/rca-006-custom-script-extension-failure.md)) |

## Design decisions and trade-offs
| Decision | Why | Trade-off |
|---|---|---|
| P0v3 in West US 3 | East US App Service quota was 0 | Region mismatch with the rest of the lab |
| Slot warm-up ping (`WEBSITE_SWAP_WARMUP_PING_*`) | Blocks a swap if `/health.php` isn't 200 | A swap takes about 70 s |
| No Log Analytics for Container Apps | Avoids ingestion cost | No stored logs, only the live stream |
| One user-assigned identity for Container Instances and Container Apps | Container Instances needs a user-assigned identity; one AcrPull assignment covers both | One identity shared by two workloads |
| Per-instance public IPs on the scale set, NSG with no inbound rules | Flexible scale sets have no default outbound access, and my cost policy blocks NAT gateways | A small hourly cost; inbound protection depends on the NSG |
| No load balancer on the scale set | Not needed for the autoscale test | Autoscale can add instances that get no work (RCA-005) |
| Scale set not in Bicep | App Service and containers already show codify and what-if; VM resources make noisy what-if output | The scale set has to be rebuilt from the plan's steps |

## Questions I expect

### App Service
**Q: Scale up vs. scale out?**
Scale up changes the instance size. In my lab it moved the app to a new worker and caused about 20-30 seconds of errors on one instance. Scale out adds instances. With autoscale it took 5 min 40 s on App Service CPU, and under 20 seconds on a Container Apps HTTP concurrency rule.

**Q: How do slots and swaps work?**
Code moves with a swap, and settings marked as slot settings stay with their slot. In phase 1, the target's settings are applied to the source and it's warmed up. In phase 2, routing switches. A warm-up ping can block the swap, and mine did for a broken build.

**Q: Why did the staging slot accept HTTP when production didn't?**
A slot has its own site configuration. HTTPS-only set on production isn't inherited by a slot that wasn't created with cloned settings, and later production changes don't update existing slots. I declared every slot's security settings in Bicep.

### Containers
**Q: Authentication vs. authorization?**
My Container Instances identity authenticated: it was a valid, enabled service principal. It had no role on the registry, so the pull was refused. The fix was AcrPull at registry scope, nothing broader.

**Q: A Container Apps revision is unhealthy. Why not just restart it?**
A restart runs the same revision with the same configuration. Probes belong to the revision, while ingress belongs to the app, so changing ingress or restarting couldn't fix my probes. A new revision with the right probes did.

### VMs and scale sets
**Q: Why didn't autoscale behave as expected?**
It decides on its own computed value, `ObservedMetricValue`, which lagged the metrics chart and differed from the raw average. I'd check that and the evaluation logs, not the chart, and turn on diagnostic logs when the autoscale setting is created, not during an incident.

**Q: Zones vs. availability sets?**
Zones are separate datacenters in a region. An availability set spreads VMs over fault and update domains in one datacenter. I saw the placement (FD0/UD0 and FD1/UD1) and learned the set is fixed at creation. Changing it means recreating the VM and keeping its disks. I checked `az vm list-skus` restrictions first because B1s was blocked in zone 2 for my subscription.

**Q: How do you manage VMs with no inbound ports?**
Run Command through the VM agent. Access is controlled by RBAC (`virtualMachines/runCommand/action`), so it needs auditing.

**Q: When would you redeploy a VM?**
When it has a host-level problem a restart doesn't fix. I measured about 1 min 41 s from request to boot, and the temp disk is wiped, which is why it's scratch space only.

**Q: How do you expand a disk without downtime?**
Expand it in Azure, rescan in the guest, then grow the partition and the filesystem. My guest still saw 4 GiB until the rescan.

**Q: SSE vs. encryption at host vs. Azure Disk Encryption?**
SSE encrypts managed disks at rest and is always on. Encryption at host adds the temp disk, caches and data on its way to storage, and needs the VM deallocated to change. Azure Disk Encryption encrypts inside the guest, can't be combined with encryption at host, and the portal says it retires on 15 September 2028.

**Q: Why mount by UUID?**
My data disk was `sdc1`, then `sda1` after a deallocate, then `sdc1` again. A device-name entry in fstab would have broken.

## Practice (answer out loud, without notes)
1. Your app needs zero downtime for a tier change. What would you change, and how would you prove it?
2. A Container Apps revision is ActivationFailed but the previous one is serving. What do you check first, and why not restart?
3. Why might adding a load balancer change the autoscale result in RCA-005?
4. Which changes would make the container Bicep deploy work in one pass on a fresh build?
5. What would you put in place to stop the staging-slot HTTP gap from coming back?
6. What changes if the Lab 6 VMs must survive a zone failure? Which properties can't be changed in place?
7. How would you find failed extensions across 200 VMs?
8. Your snapshot needs to be application-consistent for a database. What do you change?
9. A team relies on default outbound access. How do you move them to private subnets without breaking them?

### Model answers
Check your answers against these. Don't memorize them; an answer recited word for word sounds rehearsed.

**1. Zero downtime for a tier change.** Run two or more instances and turn on Health check before the change, so one instance can serve while another moves. I didn't test that, so I'd say so. I'd prove it the way I measured the problem: an availability probe every couple of seconds during the change, compared with my single-instance baseline of 3 failed requests out of 90.

**2. ActivationFailed.** Read the revision's system log first. Mine showed `Probe of StartUp failed` over 170 times. Then compare the configuration of the failing revision with the working one. Restarting runs the same revision with the same probes, so it can't change anything that belongs to the revision.

**3. A load balancer and RCA-005.** Autoscale scales on the average across instances. With all the load on one instance, the average sat near the threshold and the result was a coin flip. A load balancer spreads the work, so the average reflects real demand and new instances actually get traffic. That's my expectation from the fix demo where I loaded both instances, not something I tested with a load balancer.

**4. One-pass container deploy.** A fresh deploy fails because the app's first revision tries to pull an image that hasn't been built yet. I'd split it into two steps in a pipeline: deploy the registry, identity and role, build the image, then deploy the app. Another option is to start the app on a public placeholder image and update it after the build.

**5. Stopping the slot HTTP gap.** Declare every slot's HTTPS-only setting in Bicep, and compare slot and production configuration in reviews. As a safety net, Azure Policy has a built-in "App Service app slots should only be accessible over HTTPS" with Audit or Deny, and a "Configure App Service app slots to only be accessible over HTTPS" with Modify.

**6. Surviving a zone failure.** Use availability zones instead of an availability set, and make sure the disks are zonal too. A VM's availability set can't be changed in place (I got `PropertyChangeNotAllowed`), so moving to zones means recreating the VMs from their disks or a backup.

**7. Failed extensions at scale.** The portal had the least detail in my lab, so I wouldn't rely on it. I'd run an Azure Resource Graph query across subscriptions for VM extensions whose provisioning state is Failed, on a schedule, and alert on the result. My ops automation project runs scheduled checks like that from Azure Automation.

**8. Application-consistent snapshots.** A manual disk snapshot is crash-consistent. For a database I'd use Azure Backup with application-consistent recovery points (VSS on Windows, pre and post scripts on Linux), or at least freeze or stop the database before the snapshot. Then I'd prove a restore with an integrity check, not just a checksum.

**9. Default outbound to private subnets.** Inventory what the VMs reach outbound first. Add an explicit outbound path (NAT gateway, load balancer outbound rules or a firewall) before turning off default outbound access. Then plan a stop and start, because in Lab 6 the change only reached the VMs after a deallocate and start. Test from inside the VMs before and after.

## What I'd change for production
- Health check and two or more instances on App Service; HTTP probes on `/health` instead of TCP on Container Apps.
- A load balancer in front of the scale set, autoscale diagnostic logs from day one, and an alert on scale actions.
- CI/CD for the Bicep with what-if on pull requests, as in my CI/CD project, and the scale set written in Bicep.
- An explicit outbound method if VMs need updates, extension health alerts, and application-consistent backups instead of manual snapshots.

## Honest limits
- Each lab ran one or two instances for a few hours with no real traffic.
- The fix for zero-downtime tier changes (two instances and Health check) is from Microsoft's guidance, not something I tested.
- Run 1 of the autoscale test isn't fully explained, because the evaluation logs weren't flowing yet.
- The scale set was built in the portal and isn't in Bicep.

## AZ-104 objectives this covers
| Area | Where | AZ-104 domain |
|---|---|---|
| App Service plans, scaling, slots, TLS and access restrictions | [App Service](labs/app-service.md) | Deploy and manage Azure compute resources |
| Container Registry, Container Instances, Container Apps (revisions, scaling) | [Containers](labs/containers.md) | Deploy and manage Azure compute resources |
| VM scale sets, zones, autoscale, resize, Run Command | [VM scale set](labs/vm-scale-set.md) | Deploy and manage Azure compute resources |
| Availability sets, redeploy, disks, snapshots, encryption at host, extensions | [VM operations](labs/vm-operations.md) | Deploy and manage Azure compute resources |
| Managed identities and least-privilege roles (AcrPull) | [RCA-003](rca/rca-003-aci-acr-pull-denied.md) | Manage Azure identities and governance |
| Autoscale metrics and diagnostic logs | [RCA-005](rca/rca-005-vmss-autoscale-nondeterministic.md) | Monitor and maintain Azure resources |
| Bicep and what-if | `infra/` | Deploy and manage Azure compute resources |
| Moving resources between resource groups (a failed move) | [VM scale set](labs/vm-scale-set.md), `m3-07` | Manage Azure identities and governance |
