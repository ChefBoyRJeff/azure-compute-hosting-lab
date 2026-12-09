# Deploy and tear down

[Back to the README](../../README.md)

Every lab was built, tested and deleted on its own. These are the steps to rebuild each one from code, and how I cleaned up.

## App Service

```powershell
az deployment group create -g rg-compute-lab --template-file infra/main.bicep --parameters infra/main.bicepparam
Compress-Archive app\* $env:TEMP\p6-app.zip -Force
az webapp deploy -g rg-compute-lab -n <app-name> --src-path $env:TEMP\p6-app.zip --type zip --clean true
az webapp deploy -g rg-compute-lab -n <app-name> --slot staging --src-path $env:TEMP\p6-app.zip --type zip --clean true
```

The plan bills about $0.08/hour whether or not the app is used. Delete it after testing: delete the autoscale setting, then the web app (its slot goes with it), then the plan.

## Containers

Rebuild (fresh): set `pinnedRevisionName = ''` in `infra/m2.bicepparam`, deploy the registry, identity and role assignment, run `az acr build -r <acr> -t hello:v2 container`, then deploy the full template. (A single deploy fails on a fresh build because the app's first revision would try to pull an image that doesn't exist yet.)

## VM scale set

M3 isn't in Bicep. The portal build steps are in the M3 section of the [plan](../plan.md).

## VM operations (Lab 6)

Rebuild from code (a fresh rebuild needs the data disk to exist before attaching, and the restored disk only exists after the M3 restore, so remove `disk-lab6-restored` from `vm-as-2`'s `dataDisks` for a clean build):

```powershell
ssh-keygen -t rsa -b 4096 -f $HOME\.ssh\lab6_rsa
az group create -n rg-compute-lab -l eastus
az deployment group what-if -g rg-compute-lab -f infra/lab6/vms.bicep -p sshPublicKey="$((Get-Content $HOME\.ssh\lab6_rsa.pub -Raw).Trim())" applyFixes=true
```

## Cleanup

All resource groups were deleted after each lab. The budget `budget-compute-hosting-lab` was deleted on 12-08-2026, since it only watched the deleted resource group.

Also delete any downloaded SSH private key for `vmss-compute-lab_key`. The Lab 6 key (`~/.ssh/lab6_rsa`) was deleted in teardown.

Lab 6 registered the subscription feature `Microsoft.Compute/EncryptionAtHost`. It's free and does nothing until a VM uses it; it was kept. To remove it: `az feature unregister --namespace Microsoft.Compute --name EncryptionAtHost`.
