// Backup and disaster recovery configuration for WordPress
@description('The name of the deployment')
param appName string = 'wordpress-${uniqueString(resourceGroup().id)}'

@description('The location for all resources')
param location string = resourceGroup().location

@description('MySQL server resource ID')
param mysqlServerId string

@description('Storage account resource ID')
param storageAccountId string

@description('Container App resource ID')
param containerAppId string

@description('Backup retention days')
param backupRetentionDays int = 30

@description('Cross-region backup location')
param backupLocation string = 'West US'

// Backup vault for MySQL
resource backupVault 'Microsoft.DataProtection/backupVaults@2023-01-01' = {
  name: 'bv-wordpress-${appName}'
  location: location
  properties: {
    storageSettings: [
      {
        datastoreType: 'VaultStore'
        type: 'LocallyRedundant'
      }
    ]
    securitySettings: {
      immutabilitySettings: {
        state: 'Disabled'
      }
    }
  }
}

// Backup policy for MySQL
resource backupPolicy 'Microsoft.DataProtection/backupVaults/backupPolicies@2023-01-01' = {
  parent: backupVault
  name: 'mysql-backup-policy'
  properties: {
    datasourceTypes: [
      'Microsoft.DBforMySQL/flexibleServers'
    ]
    objectType: 'BackupPolicy'
    policyRules: [
      {
        name: 'Default'
        objectType: 'AzureRetentionRule'
        isDefault: true
        lifecycles: [
          {
            sourceDataStore: {
              dataStoreType: 'OperationalStore'
              objectType: 'DataStoreInfoBase'
            }
            targetDataStoreCopySettings: []
            deleteAfter: {
              objectType: 'AbsoluteDeleteOption'
              duration: 'P${backupRetentionDays}D'
            }
          }
        ]
      }
      {
        name: 'Daily'
        objectType: 'AzureRetentionRule'
        isDefault: false
        lifecycles: [
          {
            sourceDataStore: {
              dataStoreType: 'OperationalStore'
              objectType: 'DataStoreInfoBase'
            }
            targetDataStoreCopySettings: []
            deleteAfter: {
              objectType: 'AbsoluteDeleteOption'
              duration: 'P${backupRetentionDays}D'
            }
          }
        ]
      }
    ]
  }
}

// Backup instance for MySQL
resource backupInstance 'Microsoft.DataProtection/backupVaults/backupInstances@2023-01-01' = {
  parent: backupVault
  name: 'mysql-backup-instance'
  properties: {
    datasourceInfo: {
      datasourceType: 'Microsoft.DBforMySQL/flexibleServers'
      objectType: 'Datasource'
      resourceID: mysqlServerId
      resourceLocation: location
      resourceName: split(mysqlServerId, '/')[8]
      resourceType: 'Microsoft.DBforMySQL/flexibleServers'
      resourceUri: mysqlServerId
    }
    policyInfo: {
      policyId: backupPolicy.id
      policyParameters: {
        dataStoreParametersList: [
          {
            dataStoreType: 'OperationalStore'
            objectType: 'AzureOperationalStoreParameters'
            resourceGroupId: resourceGroup().id
          }
        ]
      }
    }
    friendlyName: 'MySQL Backup Instance'
  }
}

// Cross-region backup storage account
resource backupStorageAccount 'Microsoft.Storage/storageAccounts@2023-01-01' = {
  name: 'stbackup${uniqueString(resourceGroup().id)}'
  location: backupLocation
  sku: {
    name: 'Standard_LRS'
  }
  kind: 'StorageV2'
  properties: {
    accessTier: 'Cool'
    allowBlobPublicAccess: false
    minimumTlsVersion: 'TLS1_2'
    supportsHttpsTrafficOnly: true
    networkAcls: {
      defaultAction: 'Allow'
    }
  }
}

// Container for WordPress file backups
resource backupContainer 'Microsoft.Storage/storageAccounts/blobServices/containers@2023-01-01' = {
  parent: backupStorageAccount::storageAccount::default
  name: 'wordpress-backups'
  properties: {
    publicAccess: 'None'
    metadata: {
      description: 'WordPress file backups'
    }
  }
}

// Backup automation runbook
resource backupRunbook 'Microsoft.Automation/automationAccounts/runbooks@2023-05-15-preview' = {
  parent: automationAccount
  name: 'WordPress-Backup-Runbook'
  location: location
  properties: {
    runbookType: 'PowerShell'
    logVerbose: false
    logProgress: true
    description: 'Automated backup runbook for WordPress'
    publishContentLink: {
      uri: 'https://raw.githubusercontent.com/your-repo/wordpress-backup-script.ps1'
    }
  }
}

// Automation Account for backup jobs
resource automationAccount 'Microsoft.Automation/automationAccounts@2023-05-15-preview' = {
  name: 'aa-wordpress-backup-${appName}'
  location: location
  properties: {
    sku: {
      name: 'Basic'
    }
  }
}

// Backup schedule
resource backupSchedule 'Microsoft.Automation/automationAccounts/schedules@2023-05-15-preview' = {
  parent: automationAccount
  name: 'daily-backup-schedule'
  properties: {
    description: 'Daily backup schedule for WordPress'
    startTime: '2024-01-01T02:00:00Z'
    isEnabled: true
    interval: 1
    frequency: 'Day'
    timeZone: 'UTC'
  }
}

// Job schedule linking
resource backupJobSchedule 'Microsoft.Automation/automationAccounts/jobSchedules@2023-05-15-preview' = {
  parent: automationAccount
  name: 'backup-job-schedule'
  properties: {
    runbook: {
      name: backupRunbook.name
    }
    schedule: {
      name: backupSchedule.name
    }
    parameters: {
      ResourceGroupName: resourceGroup().name
      StorageAccountName: backupStorageAccount.name
      ContainerName: backupContainer.name
      MySQLServerId: mysqlServerId
      ContainerAppId: containerAppId
    }
  }
}

// Recovery Services Vault for additional backup
resource recoveryServicesVault 'Microsoft.RecoveryServices/vaults@2023-02-01' = {
  name: 'rsv-wordpress-${appName}'
  location: location
  sku: {
    name: 'RS0'
    tier: 'Standard'
  }
  properties: {
    upgradeDetails: {
      operationId: '00000000-0000-0000-0000-000000000000'
      startTimeUtc: '2024-01-01T00:00:00Z'
      lastUpdatedTimeUtc: '2024-01-01T00:00:00Z'
      endTimeUtc: '2024-01-01T00:00:00Z'
      status: 'Completed'
      message: 'Upgrade completed successfully'
      triggerType: 'UserTriggered'
      upgradedResourceId: resourceId('Microsoft.RecoveryServices/vaults', 'rsv-wordpress-${appName}')
      previousResourceId: resourceId('Microsoft.RecoveryServices/vaults', 'rsv-wordpress-${appName}')
    }
  }
}

// Backup policy for Recovery Services Vault
resource rsVaultBackupPolicy 'Microsoft.RecoveryServices/vaults/backupPolicies@2023-01-01' = {
  parent: recoveryServicesVault
  name: 'DefaultPolicy'
  properties: {
    backupManagementType: 'AzureIaasVM'
    schedulePolicy: {
      scheduleRunFrequency: 'Daily'
      scheduleRunTimes: [
        '2024-01-01T02:00:00Z'
      ]
      scheduleRunDays: [
        'Monday'
        'Tuesday'
        'Wednesday'
        'Thursday'
        'Friday'
        'Saturday'
        'Sunday'
      ]
    }
    retentionPolicy: {
      retentionPolicyType: 'LongTermRetentionPolicy'
      dailySchedule: {
        retentionTimes: [
          '2024-01-01T02:00:00Z'
        ]
        retentionDuration: {
          count: backupRetentionDays
          durationType: 'Days'
        }
      }
    }
  }
}

// Outputs
output backupVaultId string = backupVault.id
output backupStorageAccountId string = backupStorageAccount.id
output automationAccountId string = automationAccount.id
output recoveryServicesVaultId string = recoveryServicesVault.id
