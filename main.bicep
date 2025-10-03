// Main Bicep template for WordPress on Azure Container Apps
@description('The name of the deployment')
param appName string = 'wordpress-${uniqueString(resourceGroup().id)}'

@description('The location for all resources')
param location string = resourceGroup().location

@description('Environment name (dev, staging, prod)')
@allowed(['dev', 'staging', 'prod'])
param environment string = 'dev'

@description('WordPress admin username')
param wpAdminUser string = 'admin'

@description('WordPress admin password (will be stored in Key Vault)')
@secure()
param wpAdminPassword string

@description('WordPress admin email')
param wpAdminEmail string

@description('Database password (will be stored in Key Vault)')
@secure()
param dbPassword string

@description('Domain name for the WordPress site')
param domainName string = ''

@description('SSL certificate thumbprint (if using custom domain)')
param sslThumbprint string = ''

// Variables
var containerAppName = 'wordpress-${environment}'
var logAnalyticsName = 'logs-${appName}'
var keyVaultName = 'kv-${appName}'
var mysqlServerName = 'mysql-${appName}'
var storageAccountName = 'st${uniqueString(resourceGroup().id)}'
var containerRegistryName = 'acr${uniqueString(resourceGroup().id)}'
var appInsightsName = 'ai-${appName}'

// Log Analytics Workspace
resource logAnalytics 'Microsoft.OperationalInsights/workspaces@2022-10-01' = {
  name: logAnalyticsName
  location: location
  properties: {
    sku: {
      name: 'PerGB2018'
    }
    retentionInDays: 30
  }
}

// Application Insights
resource appInsights 'Microsoft.Insights/components@2020-02-02' = {
  name: appInsightsName
  location: location
  kind: 'web'
  properties: {
    Application_Type: 'web'
    WorkspaceResourceId: logAnalytics.id
    RetentionInDays: 30
  }
}

// Key Vault for secrets
resource keyVault 'Microsoft.KeyVault/vaults@2023-02-01' = {
  name: keyVaultName
  location: location
  properties: {
    sku: {
      family: 'A'
      name: 'standard'
    }
    tenantId: subscription().tenantId
    accessPolicies: []
    enableRbacAuthorization: true
    enableSoftDelete: true
    softDeleteRetentionInDays: 90
    enablePurgeProtection: true
    networkAcls: {
      defaultAction: 'Allow'
      bypass: 'AzureServices'
    }
  }
}


// Key Vault secrets
resource wpAdminPasswordSecret 'Microsoft.KeyVault/vaults/secrets@2023-02-01' = {
  parent: keyVault
  name: 'wp-admin-password'
  properties: {
    value: wpAdminPassword
  }
}

resource dbPasswordSecret 'Microsoft.KeyVault/vaults/secrets@2023-02-01' = {
  parent: keyVault
  name: 'db-password'
  properties: {
    value: dbPassword
  }
}

// Storage Account for WordPress files
resource storageAccount 'Microsoft.Storage/storageAccounts@2023-01-01' = {
  name: storageAccountName
  location: location
  sku: {
    name: 'Standard_LRS'
  }
  kind: 'StorageV2'
  properties: {
    accessTier: 'Hot'
    allowBlobPublicAccess: false
    minimumTlsVersion: 'TLS1_2'
    supportsHttpsTrafficOnly: true
  }
}

// File service for the storage account
resource fileService 'Microsoft.Storage/storageAccounts/fileServices@2023-01-01' = {
  parent: storageAccount
  name: 'default'
  properties: {}
}

// File share for WordPress uploads
resource fileShare 'Microsoft.Storage/storageAccounts/fileServices/shares@2023-01-01' = {
  parent: fileService
  name: 'wordpress-uploads'
  properties: {
    accessTier: 'TransactionOptimized'
    shareQuota: 100
  }
}

// Container Registry
resource containerRegistry 'Microsoft.ContainerRegistry/registries@2023-01-01-preview' = {
  name: containerRegistryName
  location: location
  sku: {
    name: 'Basic'
  }
  properties: {
    adminUserEnabled: true
  }
}

// MySQL Flexible Server
resource mysqlServer 'Microsoft.DBforMySQL/flexibleServers@2023-06-01-preview' = {
  name: mysqlServerName
  location: location
  sku: {
    name: 'Standard_B1ms'
    tier: 'Burstable'
  }
  properties: {
    administratorLogin: 'wordpress'
    administratorLoginPassword: dbPassword
    version: '8.0.21'
    storage: {
      storageSizeGB: 20
      autoGrow: 'Enabled'
      iops: 360
    }
    backup: {
      backupRetentionDays: 7
      geoRedundantBackup: 'Disabled'
    }
    highAvailability: {
      mode: 'Disabled'
    }
    maintenanceWindow: {
      customWindow: 'Disabled'
      dayOfWeek: 0
      startHour: 8
      startMinute: 0
    }
    publicNetworkAccess: 'Enabled'
    network: {
      publicNetworkAccess: 'Enabled'
    }
  }
}

// MySQL Database
resource mysqlDatabase 'Microsoft.DBforMySQL/flexibleServers/databases@2023-06-01-preview' = {
  parent: mysqlServer
  name: 'wordpress'
  properties: {
    charset: 'utf8mb4'
    collation: 'utf8mb4_unicode_ci'
  }
}


// Container Apps Environment
resource containerAppEnvironment 'Microsoft.App/managedEnvironments@2023-05-01' = {
  name: 'env-${appName}'
  location: location
  properties: {
    appLogsConfiguration: {
      destination: 'log-analytics'
      logAnalyticsConfiguration: {
        customerId: logAnalytics.properties.customerId
        sharedKey: logAnalytics.listKeys().primarySharedKey
      }
    }
  }
}

// Container App for WordPress
resource wordpressApp 'Microsoft.App/containerApps@2023-05-01' = {
  name: containerAppName
  location: location
  properties: {
    environmentId: containerAppEnvironment.id
    configuration: {
      ingress: {
        external: true
        targetPort: 80
        transport: 'http'
        allowInsecure: false
        customDomains: !empty(domainName) ? [
          {
            name: domainName
            certificateId: !empty(sslThumbprint) ? sslThumbprint : null
          }
        ] : []
      }
      secrets: [
        {
          name: 'wp-admin-password'
          keyVaultUrl: wpAdminPasswordSecret.properties.secretUriWithVersion
          identity: 'system'
        }
        {
          name: 'db-password'
          keyVaultUrl: dbPasswordSecret.properties.secretUriWithVersion
          identity: 'system'
        }
        {
          name: 'storage-connection-string'
          value: 'DefaultEndpointsProtocol=https;AccountName=${storageAccount.name};AccountKey=${storageAccount.listKeys().keys[0].value};EndpointSuffix=${az.environment().suffixes.storage}'
        }
        {
          name: 'registry-password'
          value: containerRegistry.listCredentials().passwords[0].value
        }
      ]
      registries: [
        {
          server: containerRegistry.properties.loginServer
          username: containerRegistry.listCredentials().username
          passwordSecretRef: 'registry-password'
        }
      ]
    }
    template: {
      containers: [
        {
          name: 'wordpress'
          image: '${containerRegistry.properties.loginServer}/wordpress:latest'
          resources: {
            cpu: json('0.5')
            memory: '1Gi'
          }
          env: [
            {
              name: 'WORDPRESS_DB_HOST'
              value: '${mysqlServer.properties.fullyQualifiedDomainName}:3306'
            }
            {
              name: 'WORDPRESS_DB_NAME'
              value: 'wordpress'
            }
            {
              name: 'WORDPRESS_DB_USER'
              value: 'wordpress'
            }
            {
              name: 'WORDPRESS_DB_PASSWORD'
              secretRef: 'db-password'
            }
            {
              name: 'WORDPRESS_ADMIN_USER'
              value: wpAdminUser
            }
            {
              name: 'WORDPRESS_ADMIN_PASSWORD'
              secretRef: 'wp-admin-password'
            }
            {
              name: 'WORDPRESS_ADMIN_EMAIL'
              value: wpAdminEmail
            }
            {
              name: 'WORDPRESS_CONFIG_EXTRA'
              value: 'define("WP_REDIS_HOST", "redis"); define("WP_REDIS_PORT", 6379);'
            }
            {
              name: 'AZURE_STORAGE_CONNECTION_STRING'
              secretRef: 'storage-connection-string'
            }
          ]
          volumeMounts: [
            {
              volumeName: 'wordpress-uploads'
              mountPath: '/var/www/html/wp-content/uploads'
            }
          ]
        }
        {
          name: 'redis'
          image: 'redis:7-alpine'
          resources: {
            cpu: json('0.25')
            memory: '256Mi'
          }
          env: [
            {
              name: 'REDIS_PASSWORD'
              value: ''
            }
          ]
        }
      ]
      volumes: [
        {
          name: 'wordpress-uploads'
          storageType: 'AzureFile'
          storageName: fileShare.name
        }
      ]
      scale: {
        minReplicas: 1
        maxReplicas: 10
        rules: [
          {
            name: 'http-scaling'
            http: {
              metadata: {
                concurrentRequests: '30'
              }
            }
          }
        ]
      }
    }
  }
}

// Outputs
output containerAppUrl string = wordpressApp.properties.configuration.ingress.fqdn
output keyVaultName string = keyVault.name
output containerRegistryName string = containerRegistry.name
output mysqlServerName string = mysqlServer.name
output storageAccountName string = storageAccount.name
output appInsightsInstrumentationKey string = appInsights.properties.InstrumentationKey
