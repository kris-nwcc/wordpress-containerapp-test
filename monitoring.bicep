// Monitoring and alerting configuration for WordPress on Container Apps
@description('The name of the deployment')
param appName string = 'wordpress-${uniqueString(resourceGroup().id)}'

@description('The location for all resources')
param location string = resourceGroup().location

@description('Email address for alerts')
param alertEmail string

@description('Application Insights resource ID')
param appInsightsId string

@description('Log Analytics Workspace resource ID')
param logAnalyticsId string

@description('Container App resource ID')
param containerAppId string

// Action Group for notifications
resource actionGroup 'Microsoft.Insights/actionGroups@2023-01-01' = {
  name: 'ag-wordpress-alerts-${appName}'
  location: 'Global'
  properties: {
    groupShortName: 'wp-alerts'
    enabled: true
    emailReceivers: [
      {
        name: 'wordpress-admin'
        emailAddress: alertEmail
        useCommonAlertSchema: true
      }
    ]
    smsReceivers: []
    webhookReceivers: []
    itsmReceivers: []
    azureAppPushReceivers: []
    automationRunbookReceivers: []
    voiceReceivers: []
    logicAppReceivers: []
    azureFunctionReceivers: []
    armRoleReceivers: []
  }
}

// Alert: High CPU Usage
resource cpuAlert 'Microsoft.Insights/metricAlerts@2018-03-01' = {
  name: 'wordpress-high-cpu-${appName}'
  location: 'Global'
  properties: {
    description: 'Alert when WordPress container CPU usage is high'
    severity: 2
    enabled: true
    scopes: [
      containerAppId
    ]
    evaluationFrequency: 'PT1M'
    windowSize: 'PT5M'
    criteria: {
      'odata.type': 'Microsoft.Azure.Monitor.SingleResourceMultipleMetricCriteria'
      allOf: [
        {
          name: 'HighCPU'
          metricName: 'CpuUsage'
          operator: 'GreaterThan'
          threshold: 80
          timeAggregation: 'Average'
          criterionType: 'StaticThresholdCriterion'
        }
      ]
    }
    actions: [
      {
        actionGroupId: actionGroup.id
      }
    ]
  }
}

// Alert: High Memory Usage
resource memoryAlert 'Microsoft.Insights/metricAlerts@2018-03-01' = {
  name: 'wordpress-high-memory-${appName}'
  location: 'Global'
  properties: {
    description: 'Alert when WordPress container memory usage is high'
    severity: 2
    enabled: true
    scopes: [
      containerAppId
    ]
    evaluationFrequency: 'PT1M'
    windowSize: 'PT5M'
    criteria: {
      'odata.type': 'Microsoft.Azure.Monitor.SingleResourceMultipleMetricCriteria'
      allOf: [
        {
          name: 'HighMemory'
          metricName: 'MemoryUsage'
          operator: 'GreaterThan'
          threshold: 85
          timeAggregation: 'Average'
          criterionType: 'StaticThresholdCriterion'
        }
      ]
    }
    actions: [
      {
        actionGroupId: actionGroup.id
      }
    ]
  }
}

// Alert: Container App Unhealthy
resource unhealthyAlert 'Microsoft.Insights/metricAlerts@2018-03-01' = {
  name: 'wordpress-unhealthy-${appName}'
  location: 'Global'
  properties: {
    description: 'Alert when WordPress container app is unhealthy'
    severity: 1
    enabled: true
    scopes: [
      containerAppId
    ]
    evaluationFrequency: 'PT1M'
    windowSize: 'PT5M'
    criteria: {
      'odata.type': 'Microsoft.Azure.Monitor.SingleResourceMultipleMetricCriteria'
      allOf: [
        {
          name: 'Unhealthy'
          metricName: 'HealthyReplicas'
          operator: 'LessThan'
          threshold: 1
          timeAggregation: 'Average'
          criterionType: 'StaticThresholdCriterion'
        }
      ]
    }
    actions: [
      {
        actionGroupId: actionGroup.id
      }
    ]
  }
}

// Alert: High Response Time
resource responseTimeAlert 'Microsoft.Insights/metricAlerts@2018-03-01' = {
  name: 'wordpress-slow-response-${appName}'
  location: 'Global'
  properties: {
    description: 'Alert when WordPress response time is high'
    severity: 2
    enabled: true
    scopes: [
      appInsightsId
    ]
    evaluationFrequency: 'PT1M'
    windowSize: 'PT5M'
    criteria: {
      'odata.type': 'Microsoft.Azure.Monitor.SingleResourceMultipleMetricCriteria'
      allOf: [
        {
          name: 'SlowResponse'
          metricName: 'requests/duration'
          operator: 'GreaterThan'
          threshold: 5000
          timeAggregation: 'Average'
          criterionType: 'StaticThresholdCriterion'
        }
      ]
    }
    actions: [
      {
        actionGroupId: actionGroup.id
      }
    ]
  }
}

// Alert: High Error Rate
resource errorRateAlert 'Microsoft.Insights/metricAlerts@2018-03-01' = {
  name: 'wordpress-high-errors-${appName}'
  location: 'Global'
  properties: {
    description: 'Alert when WordPress error rate is high'
    severity: 1
    enabled: true
    scopes: [
      appInsightsId
    ]
    evaluationFrequency: 'PT1M'
    windowSize: 'PT5M'
    criteria: {
      'odata.type': 'Microsoft.Azure.Monitor.SingleResourceMultipleMetricCriteria'
      allOf: [
        {
          name: 'HighErrorRate'
          metricName: 'requests/failed'
          operator: 'GreaterThan'
          threshold: 10
          timeAggregation: 'Count'
          criterionType: 'StaticThresholdCriterion'
        }
      ]
    }
    actions: [
      {
        actionGroupId: actionGroup.id
      }
    ]
  }
}

// Alert: Database Connection Issues
resource dbConnectionAlert 'Microsoft.Insights/metricAlerts@2018-03-01' = {
  name: 'wordpress-db-connection-${appName}'
  location: 'Global'
  properties: {
    description: 'Alert when database connection issues are detected'
    severity: 1
    enabled: true
    scopes: [
      logAnalyticsId
    ]
    evaluationFrequency: 'PT5M'
    windowSize: 'PT10M'
    criteria: {
      'odata.type': 'Microsoft.Azure.Monitor.SingleResourceMultipleMetricCriteria'
      allOf: [
        {
          name: 'DBConnectionError'
          metricName: 'WordPress_Database_Connection_Errors'
          operator: 'GreaterThan'
          threshold: 5
          timeAggregation: 'Count'
          criterionType: 'StaticThresholdCriterion'
        }
      ]
    }
    actions: [
      {
        actionGroupId: actionGroup.id
      }
    ]
  }
}

// Dashboard for WordPress monitoring
resource dashboard 'Microsoft.Portal/dashboards@2020-09-01-preview' = {
  name: 'wordpress-dashboard-${appName}'
  location: location
  properties: {
    lenses: [
      {
        order: 0
        parts: [
          {
            position: {
              x: 0
              y: 0
              rowSpan: 4
              colSpan: 6
            }
            metadata: {
              inputs: [
                {
                  name: 'ComponentId'
                  value: {
                    Name: appInsightsId
                    ResourceGroup: resourceGroup().name
                    SubscriptionId: subscription().id
                  }
                }
                {
                  name: 'Scope'
                  value: {
                    resourceIds: [
                      appInsightsId
                    ]
                  }
                }
                {
                  name: 'TimeRange'
                  value: {
                    relative: {
                      duration: 3600000
                    }
                    showUTCTime: false
                    granularity: '1m'
                  }
                }
                {
                  name: 'QueryInputs'
                  value: {
                    query: 'requests | summarize count() by bin(timestamp, 1m) | render timechart'
                    title: 'Request Rate'
                    visualization: {
                      chartType: 'Line'
                      legendOptions: {
                        isVisible: true
                        position: 'Bottom'
                      }
                    }
                  }
                }
              ]
            }
            type: 'Extension/Microsoft_OperationsManagementSuite_Workspace/PartType/LogsDashboardPart'
          }
        ]
      }
    ]
    metadata: {
      model: {
        timeRange: {
          value: {
            relative: {
              duration: 3600000
            }
          }
          type: 'MsPortalFx.Composition.Configuration.ValueTypes.TimeRange'
        }
        filterLocale: {
          value: 'en-us'
        }
        filters: {
          value: {
            MsPortalFx_TimeRange: {
              model: {
                format: 'utc'
                granularity: 'auto'
                relative: '3600000'
              }
              displayCache: {
                name: 'UTC (Coordinated Universal Time)'
                value: 'Past Hour'
              }
              filteredCache: {
                name: 'UTC (Coordinated Universal Time)'
                value: 'Past Hour'
              }
            }
          }
        }
      }
    }
  }
}

// Outputs
output actionGroupId string = actionGroup.id
output dashboardId string = dashboard.id
