// AZ-104 gap session (12-11-2026): a B1 Linux web app for the App Service backup and restore test.
// Settings follow azure-compute-hosting-lab infra/main.bicep (HTTPS only, TLS 1.2, basic auth off, PHP 8.5 so
// files in wwwroot are served as-is). Resource group: rg-az104-gaps.
targetScope = 'resourceGroup'

@description('Region. App Service quota in eastus was 0 for P0v4 in the compute lab, so the build script falls back to westus3.')
param location string

param planName string = 'asp-gaps'

param appName string = 'app-gaps-${uniqueString(resourceGroup().id)}'

param tags object = {
  project: 'az104-gaps'
  environment: 'lab'
  owner: 'jeff'
  costCenter: 'CC-1001'
}

resource plan 'Microsoft.Web/serverfarms@2024-04-01' = {
  name: planName
  location: location
  tags: tags
  kind: 'linux'
  sku: {
    name: 'B1' // lowest tier that supports backups (Microsoft Learn: manage-backup)
    capacity: 1
  }
  properties: {
    reserved: true
    zoneRedundant: false
  }
}

resource app 'Microsoft.Web/sites@2024-04-01' = {
  name: appName
  location: location
  tags: tags
  kind: 'app,linux'
  properties: {
    serverFarmId: plan.id
    httpsOnly: true
    clientAffinityEnabled: false
    publicNetworkAccess: 'Enabled'
    siteConfig: {
      linuxFxVersion: 'PHP|8.5'
      minTlsVersion: '1.2'
      scmMinTlsVersion: '1.2'
      ftpsState: 'Disabled'
      alwaysOn: false
    }
  }
}

resource appSettings 'Microsoft.Web/sites/config@2024-04-01' = {
  parent: app
  name: 'appsettings'
  properties: {
    GAP_MARKER: 'v1'
  }
}

resource scmBasicAuth 'Microsoft.Web/sites/basicPublishingCredentialsPolicies@2024-04-01' = {
  parent: app
  name: 'scm'
  properties: {
    allow: false
  }
}

resource ftpBasicAuth 'Microsoft.Web/sites/basicPublishingCredentialsPolicies@2024-04-01' = {
  parent: app
  name: 'ftp'
  properties: {
    allow: false
  }
}

output appName string = app.name
output defaultHostName string = app.properties.defaultHostName
