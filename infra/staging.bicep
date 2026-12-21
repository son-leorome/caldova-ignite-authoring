param planName string
param githubSubject string
param webAppName string = 'caldova-stage-${uniqueString(resourceGroup().id)}'

resource plan 'Microsoft.Web/serverfarms@2024-11-01' existing = {
  name: planName
}

resource stage 'Microsoft.Web/sites@2024-11-01' = {
  name: webAppName
  location: resourceGroup().location
  tags: {
    environment: 'staging'
  }
  properties: {
    serverFarmId: plan.id
    httpsOnly: true
    clientAffinityEnabled: false
    siteConfig: {
      netFrameworkVersion: 'v4.0'
      use32BitWorkerProcess: false
      minTlsVersion: '1.2'
      scmMinTlsVersion: '1.2'
      ftpsState: 'Disabled'
      appSettings: [
        {
          name: 'Catalog__AsOfDate'
          value: '2026-12-15'
        }
      ]
    }
  }
}

module pipeline './pipeline.bicep' = {
  name: 'caldova-staging-pipeline'
  params: {
    webAppName: stage.name
    githubSubject: githubSubject
    identityPrefix: 'caldova-stage-github'
  }
}

output clientId string = pipeline.outputs.clientId
output hostname string = stage.properties.defaultHostName
