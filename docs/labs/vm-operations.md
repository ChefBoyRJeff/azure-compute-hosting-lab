# Lab 6: VM operations

[Back to the README](../../README.md)

Built and torn down on 11-05-2026 in East US. Evidence files `lab6-*` are in [evidence](../evidence/).

Added after M0-M4 to cover the VM operations that the scale set milestone didn't: availability sets, restart vs redeploy, disk operations, encryption at host, and extension troubleshooting. Built in the portal, checked from inside the VMs with Run Command (no inbound ports, no public IPs), then codified in [`infra/lab6/vms.bicep`](../../infra/lab6/vms.bicep) and fixed through code.

```mermaid
flowchart LR
  subgraph RG[rg-compute-lab - East US]
    as[Availability set avail-lab6<br/>Aligned, 2 FD / 5 UD]
    subgraph V[vnet-lab6: 10.3.0.0/16 + 10.60.0.0/16]
      s1[default 10.3.0.0/24] --- vm1[vm-as-1 B1s<br/>FD0/UD0, encryption at host]
      s2[snet-vm 10.60.1.0/24] --- vm2[vm-as-2 B1s<br/>FD1/UD1, CustomScript]
    end
    as -.- vm1 & vm2
    d1[(disk-lab6-data<br/>4 -> 8 GiB)] --- vm1
    d1 -.snapshot.-> sn[(snap-lab6-data<br/>incremental)]
    sn -.restore.-> d2[(disk-lab6-restored)] --- vm2
  end
  ops([Operator]) -.Run Command.-> vm1 & vm2
```

## Results

| Milestone | What was tested | Result |
|---|---|---|
| M1 Availability set | 2 VMs in `avail-lab6`; remove a VM from the set; move it to another set | VMs placed in FD0/UD0 and FD1/UD1. Removing was a silent no-op (exit 0, still in the set); moving was rejected: `PropertyChangeNotAllowed` |
| M2 Restart vs redeploy | Physical host (hashed), temp disk marker, OS disk marker, IP, FD/UD | Restart: same host, temp disk kept. Redeploy: new host, temp disk wiped, OS disk/IP/FD/UD kept; ~1 min 41 s request to boot |
| M3 Disks | Attach, format by LUN, snapshot online, expand online, restore to the other VM | Snapshot of a mounted disk worked; 4 -> 8 GiB online, but the guest needed a rescan, `growpart` and `resize2fs`; restored copy: checksum match, post-snapshot file absent |
| M4 Encryption at host | Register feature, enable on a running VM, deallocate -> enable -> start | Feature registered in 4 s; running VM rejected (`OperationNotAllowed ... only when VM is in deallocated state`); SSE type unchanged. Disks created by the portal wizards allowed export (AllowAll): all set to DenyAll |
| M5 Extension failure | Custom Script with a missing prerequisite ([RCA-006](../rca/rca-006-custom-script-extension-failure.md)) | Extension Provisioning failed while the VM stayed Succeeded / Running; root cause in the instance view stderr; fixed with an idempotent script |
| M6 Bicep | What-if against the portal build, then fixes through code | Pass 1: 0 real drift (6 noise lines); pass 2: exactly 2 fixes (private subnets, disk tags); outbound REACHABLE -> UNREACHABLE only after deallocate/start |

## Findings worth knowing
- An exit code of 0 is not proof. `az vm update --remove availabilitySet` sent a real write that succeeded and changed nothing.
- fstab by UUID saved the mount. The data disk was `/dev/sdc1`, then `/dev/sda1` after a deallocate, then `/dev/sdc1` again; it mounted every time because fstab used the UUID with `nofail`.
- Provisioning state is not health. A failed extension left the VM `Succeeded`, and the portal Overview had no banner. The portal's "View detailed status" had the least detail (`ComponentStatus/ErrorClarification/failed/2`); the instance view had the stderr.
- Default outbound access was on in the VNet the VM wizard created (`defaultOutboundAccess` unset), although Microsoft's docs say the portal defaults to private subnets. The fix through code reached the VMs only after a stop (deallocate) and start.
- Portal text on ADE: *"Azure Disk Encryption ... will be retired on 15 September 2028 ... migrate to encryption at host"* and *"Azure Disk Encryption can't be enabled on disks that have encryption at host enabled."*

## Evidence

| Evidence | Contents |
|---|---|
| `lab6-00-preflight.txt` | Sizes and encryption-at-host support, availability set SKUs, quota, policy detail, prices |
| `lab6-01-availability-set.txt` | Placement by FD/UD, exposure, two negative tests, findings F1-F11 |
| `lab6-02-restart-vs-redeploy.txt` | Three probes from inside the VM and the summary table |
| `lab6-03-disks.txt` | Format by LUN, snapshot, online expansion, restore with checksum |
| `lab6-04-encryption-at-host.txt` | Feature registration, rejected change, enable, disk network-access fix |
| `lab6-05-extension-failure.txt` | Break, diagnosis (CLI, instance view, guest logs), fix |
| `lab6-06-bicep-whatif.txt` | Lint failure and fix, what-if passes 1-3, deploy, outbound before/after |
| `lab6-07-teardown.txt` | Final checks, inventory, deletion and verification |

## Cost

Cost: 2 × B1s at $0.0104/h plus small Standard SSD disks and an incremental snapshot, for about 2.5 hours: estimated well under $0.25.
