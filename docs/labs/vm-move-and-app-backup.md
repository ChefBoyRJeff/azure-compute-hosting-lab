# AZ-104 gap session: moving a VM and backing up a web app

[Back to the README](../../README.md)

12-11-2026 · Status: completed, verified, torn down 12-12-2026 · Resource groups: `rg-az104-gaps`, `rg-az104-gaps-moved` · Evidence files `gaps-*` are in [evidence](../evidence/)

## Why I did it

Two compute skills from my AZ-104 coverage review were still only partly covered:

- **Moving a VM to another resource group.** In M3 my only move attempt failed validation (an SSH key resource can't be moved), so I had never seen a VM actually move.
- **App Service backup and restore.** The App Service milestone covered slots, scaling and settings, but not backups.

Both ran on resources from the gap session's shared build: the VMs come from `core.bicep` in the hub-spoke repo, and the web app from [`infra/az104-gaps/webapp.bicep`](../../infra/az104-gaps/webapp.bicep).

## VM move

`vm-client` (B1s, zone 1) sat in `vnet-gaps-app` with `vm-web`. I moved only the VM, its OS disk and its NIC to `rg-az104-gaps-moved`, leaving the VNet behind.

| Check | Result | Evidence |
|---|---|---|
| Move of 3 resources (VM, disk, NIC) | Finished in **277 s** | `gaps-01` |
| Restart? | Boot time 2026-12-11 15:30:28 UTC before and after: **not restarted** | `gaps-01` |
| Traffic after the move | `vm-client` -> `vm-web:8080` still `http=200`; the NIC stayed in the same subnet, which is now in another resource group | `gaps-01` |

**My prediction was wrong.** My checklist said a VM move would have to take the VNet with it, so I expected this move to be refused. It succeeded. Moving to another resource group changes the resource IDs but not where the NIC is plugged in. Moving to another subscription, where the VNet can't follow, has stricter rules, and I didn't test that.

I kept `vm-ops` out of it on purpose: Azure Backup was protecting it, and a VM with restore points has its own move rules. `vm-client` had no backup and no extensions.

## App Service backup and restore

A B1 Linux plan (the lowest tier that supports backups) with one app, `app-gaps-...`, HTTPS only, basic publishing auth off. A custom backup needs a storage container and a SAS URL, so the storage account in `core.bicep` kept shared key access on for this test.

| Step | Result | Evidence |
|---|---|---|
| Deploy in East US | Failed preflight validation for `Microsoft.Web/serverFarms` with no inner error. My guess is the same App Service quota limit as in M1 (`m1-00`); not confirmed | `gaps-02` |
| Deploy in West US 3 | Succeeded | `gaps-02` |
| Mark v1 | `marker.txt = v1` in wwwroot, app setting `GAP_MARKER = v1` | `gaps-02` |
| First backup (id 17) | **Failed**: `Storage access failed ... (409) Conflict`. Cause in [RCA-007](../rca/rca-007-az-cmd-ampersand.md) | `gaps-02` |
| Second backup (id 18) | Succeeded in 22 s, 26,725 bytes | `gaps-02` |
| Change to v2 | Both the file and the setting set to v2 | `gaps-02` |
| Restore backup 18 over the app | Command returned after 66 s; **v1 served 130 s after the restore started**. File and app setting both back to v1 | `gaps-02` |

The restore brings back app settings as well as files. That's worth knowing before restoring over a live app: a setting changed since the backup will be rolled back too.

## Problems worth telling

- [RCA-007](../rca/rca-007-az-cmd-ampersand.md): on Windows, `az` cut every argument at the first `&`. It broke the backup's SAS URL and two REST queries in the same script.
- [RCA-008](../rca/rca-008-moved-vm-nic-left-behind.md): after the move, deleting `vm-client` left its NIC behind, and that NIC blocked the VNet, NSG and ASG deletes in teardown.

## Teardown

On 12-12-2026: VMs first, then everything else except the backup vault and the storage account. Four network resources failed until the leftover NIC was gone (RCA-008), and a cleanup script finished them. `rg-az104-gaps-moved` was deleted. The web app and its plan were deleted in the first pass. Evidence: `gaps-03`.

## Limitations

- One move, within one subscription and region, of a VM with no backup and no extensions. I didn't test a move to another subscription.
- One backup and one restore over the same app. I didn't restore to a new app or a slot, and didn't test a backup schedule.
- The backup used a SAS URL to a container with shared key access on. Backups with a managed identity weren't tested.
