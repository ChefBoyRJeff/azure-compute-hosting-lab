# RCA-008: a moved VM's NIC survived the VM delete and blocked teardown

Milestone: AZ-104 gap session teardown · Date: 12-12-2026 (times Eastern) · Evidence: `gaps-03-teardown.txt`

## Summary
All three gap-session VMs were built with `deleteOption: Delete` on their NIC and OS disk, so deleting a VM should delete both. For `vm-web` and `vm-ops` it did. For `vm-client`, which I had moved to `rg-az104-gaps-moved` the day before, the NIC (`nic-vm-client`) stayed. It was still in `snet-app` and still a member of `asg-clients`, so deleting `vnet-gaps-app`, `nsg-gaps-app`, `asg-web` and `asg-clients` failed twice. Deleting the moved resource group removed the NIC, and a cleanup script deleted the other four.

## Impact
None on cost (a NIC is free) and nothing left running. Teardown took two scripts instead of one.

## Timeline
| Time (ET) | Event |
|---|---|
| 12-11 11:38 AM | `vm-client`, its disk and NIC moved to `rg-az104-gaps-moved` (277 s) |
| 12-12 10:22:43 AM | Teardown deletes the three VMs (12 to 13 s each) |
| 10:23:24 AM | Pass 1: 11 of 15 resources deleted; the VNet, NSG and both ASGs fail ("Some resources failed to be deleted") |
| 10:23 to 10:26 AM | Pass 2 fails the same way. The script finds `rg-az104-gaps-moved` still holds `nic-vm-client` and deletes the group |
| 10:26:05 AM | Leftovers: `asg-web`, `asg-clients`, `nsg-gaps-app`, `vnet-gaps-app` |
| 10:31:34 AM | `gap-cleanup`: VNet, then NSG, then both ASGs deleted; only the backup vault remains |

## Root cause
Confirmed: `nic-vm-client` outlived its VM and kept the subnet, NSG association and ASG membership in use.

Not confirmed: why it outlived its VM. The only difference from the two NICs that were deleted is the move. My hypothesis is that the move didn't keep the NIC's delete option on the VM. I didn't read `vm-client`'s `networkProfile` after the move, so I can't prove it.

## Remediation
Deleted the resource group holding the NIC, then deleted the network resources in dependency order: VNet (frees the NSG), NSG, ASGs.

## Prevention
- Before teardown, list every NIC in every resource group involved, not just the VMs.
- After a VM move, check `az vm show --query "networkProfile.networkInterfaces[].deleteOption"` and the same for the OS disk.
- Teardown scripts delete in dependency order and stop with a list of what's left, which is what made this one easy to finish.
