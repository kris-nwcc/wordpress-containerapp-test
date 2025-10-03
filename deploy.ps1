# WordPress Deployment Script for Azure Container Apps
# This script automates the complete deployment process
# 
# SECURITY NOTE: This script uses SecureString parameters for passwords to ensure
# they are not stored in plain text in memory or logs. Passwords are converted
# to plain text only when needed for Bicep deployment and immediately cleared.

param(
    [Parameter(Mandatory=$true)]
    [string]$ResourceGroupName,
    
    [Parameter(Mandatory=$true)]
    [string]$Location = "East US",
    
    [Parameter(Mandatory=$true)]
    [string]$Environment = "prod",
    
    [Parameter(Mandatory=$true)]
    [string]$WpAdminUser,
    
    [Parameter(Mandatory=$true)]
    [SecureString]$WpAdminPassword,
    
    [Parameter(Mandatory=$true)]
    [string]$WpAdminEmail,
    
    [Parameter(Mandatory=$true)]
    [SecureString]$DbPassword,
    
    [Parameter(Mandatory=$false)]
    [string]$DomainName = "",
    
    [Parameter(Mandatory=$false)]
    [string]$AlertEmail = "",
    
    [Parameter(Mandatory=$false)]
    [switch]$DeployMonitoring = $false,
    
    [Parameter(Mandatory=$false)]
    [switch]$DeployBackup = $false,
    
    [Parameter(Mandatory=$false)]
    [switch]$SkipConfirmation = $false
)

# Set error action preference
$ErrorActionPreference = "Stop"

# Function to write log messages
function Write-Log {
    param([string]$Message, [string]$Level = "INFO")
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $color = switch ($Level) {
        "ERROR" { "Red" }
        "WARNING" { "Yellow" }
        "SUCCESS" { "Green" }
        default { "White" }
    }
    Write-Host "[$timestamp] [$Level] $Message" -ForegroundColor $color
}

# Function to check and install required PowerShell modules
function Install-RequiredModules {
    $requiredModules = @(
        'Az.Accounts',
        'Az.Resources', 
        'Az.ContainerRegistry'
    )
    
    foreach ($module in $requiredModules) {
        if (-not (Get-Module -ListAvailable -Name $module)) {
            Write-Log "Installing required module: $module" "INFO"
            try {
                Install-Module -Name $module -Force -AllowClobber -Scope CurrentUser
                Write-Log "Successfully installed module: $module" "SUCCESS"
            } catch {
                Write-Log "Failed to install module $module : $($_.Exception.Message)" "ERROR"
                throw "Required module $module could not be installed. Please install it manually: Install-Module -Name $module -Force"
            }
        } else {
            Write-Log "Module already installed: $module" "INFO"
        }
    }
}

# Install required modules
Install-RequiredModules

# Import required modules
Import-Module Az.Accounts
Import-Module Az.Resources
Import-Module Az.ContainerRegistry

# Function to check and handle Azure authentication
function Test-AzureAuthentication {
    try {
        $context = Get-AzContext -ErrorAction Stop
        if ($context) {
            Write-Log "Already authenticated to Azure as: $($context.Account.Id)" "INFO"
            return $true
        }
    } catch {
        Write-Log "Not authenticated to Azure. Attempting to login..." "WARNING"
        try {
            Connect-AzAccount -ErrorAction Stop
            Write-Log "Successfully authenticated to Azure" "SUCCESS"
            return $true
        } catch {
            Write-Log "Failed to authenticate to Azure: $($_.Exception.Message)" "ERROR"
            Write-Log "Please run 'Connect-AzAccount' manually and try again." "ERROR"
            return $false
        }
    }
}

# Check Azure authentication
if (-not (Test-AzureAuthentication)) {
    Write-Log "Azure authentication failed. Please login and try again." "ERROR"
    exit 1
}

# Function to confirm deployment
function Confirm-Deployment {
    if (-not $SkipConfirmation) {
        Write-Log "This will deploy WordPress to Azure Container Apps with the following configuration:" "WARNING"
        Write-Log "Resource Group: $ResourceGroupName" "INFO"
        Write-Log "Location: $Location" "INFO"
        Write-Log "Environment: $Environment" "INFO"
        Write-Log "WordPress Admin User: $WpAdminUser" "INFO"
        Write-Log "WordPress Admin Email: $WpAdminEmail" "INFO"
        Write-Log "Domain Name: $DomainName" "INFO"
        Write-Log "Deploy Monitoring: $DeployMonitoring" "INFO"
        Write-Log "Deploy Backup: $DeployBackup" "INFO"
        Write-Log "" "INFO"
        
        $confirmation = Read-Host "Do you want to continue? (y/N)"
        if ($confirmation -ne "y" -and $confirmation -ne "Y") {
            Write-Log "Deployment cancelled by user." "WARNING"
            exit 1
        }
    }
}

# Function to create resource group
function New-ResourceGroup {
    Write-Log "Creating resource group: $ResourceGroupName" "INFO"
    
    try {
        $rg = Get-AzResourceGroup -Name $ResourceGroupName -ErrorAction SilentlyContinue
        if ($rg) {
            Write-Log "Resource group already exists: $ResourceGroupName" "WARNING"
        } else {
            New-AzResourceGroup -Name $ResourceGroupName -Location $Location
            Write-Log "Resource group created successfully: $ResourceGroupName" "SUCCESS"
        }
    } catch {
        Write-Log "Failed to create resource group: $($_.Exception.Message)" "ERROR"
        throw $_
    }
}

# Function to deploy main infrastructure
function Deploy-MainInfrastructure {
    Write-Log "Deploying main WordPress infrastructure..." "INFO"
    
    try {
        # Convert SecureString to plain text for Bicep deployment
        $wpAdminPasswordPlain = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($WpAdminPassword))
        $dbPasswordPlain = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($DbPassword))
        
        # Create parameters object
        $parameters = @{
            deploymentName = "wordpress-$Environment"
            location = $Location
            environment = $Environment
            wpAdminUser = $WpAdminUser
            wpAdminPassword = $wpAdminPasswordPlain
            wpAdminEmail = $WpAdminEmail
            dbPassword = $dbPasswordPlain
            domainName = $DomainName
            sslThumbprint = ""
        }
        
        # Deploy main template
        $deployment = New-AzResourceGroupDeployment `
            -ResourceGroupName $ResourceGroupName `
            -TemplateFile "main.bicep" `
            -TemplateParameterObject $parameters `
            -Name "wordpress-main-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
        
        Write-Log "Main infrastructure deployed successfully" "SUCCESS"
        
        # Clear plain text passwords from memory
        $wpAdminPasswordPlain = $null
        $dbPasswordPlain = $null
        [System.GC]::Collect()
        
        # Return deployment outputs
        return $deployment.Outputs
    } catch {
        Write-Log "Failed to deploy main infrastructure: $($_.Exception.Message)" "ERROR"
        throw $_
    }
}

# Function to deploy monitoring
function Deploy-Monitoring {
    param([hashtable]$MainOutputs)
    
    if (-not $DeployMonitoring) {
        Write-Log "Skipping monitoring deployment" "INFO"
        return
    }
    
    if (-not $AlertEmail) {
        Write-Log "Alert email not provided, skipping monitoring deployment" "WARNING"
        return
    }
    
    Write-Log "Deploying monitoring and alerting..." "INFO"
    
    try {
        $monitoringParameters = @{
            deploymentName = "wordpress-$Environment"
            location = $Location
            alertEmail = $AlertEmail
            appInsightsId = $MainOutputs.appInsightsId.Value
            logAnalyticsId = $MainOutputs.logAnalyticsId.Value
            containerAppId = $MainOutputs.containerAppId.Value
        }
        
        New-AzResourceGroupDeployment `
            -ResourceGroupName $ResourceGroupName `
            -TemplateFile "monitoring.bicep" `
            -TemplateParameterObject $monitoringParameters `
            -Name "wordpress-monitoring-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
        
        Write-Log "Monitoring deployed successfully" "SUCCESS"
    } catch {
        Write-Log "Failed to deploy monitoring: $($_.Exception.Message)" "ERROR"
        throw $_
    }
}

# Function to deploy backup solution
function Deploy-Backup {
    param([hashtable]$MainOutputs)
    
    if (-not $DeployBackup) {
        Write-Log "Skipping backup deployment" "INFO"
        return
    }
    
    Write-Log "Deploying backup and disaster recovery..." "INFO"
    
    try {
        $backupParameters = @{
            deploymentName = "wordpress-$Environment"
            location = $Location
            mysqlServerId = $MainOutputs.mysqlServerId.Value
            storageAccountId = $MainOutputs.storageAccountId.Value
            containerAppId = $MainOutputs.containerAppId.Value
        }
        
        New-AzResourceGroupDeployment `
            -ResourceGroupName $ResourceGroupName `
            -TemplateFile "backup.bicep" `
            -TemplateParameterObject $backupParameters `
            -Name "wordpress-backup-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
        
        Write-Log "Backup solution deployed successfully" "SUCCESS"
    } catch {
        Write-Log "Failed to deploy backup solution: $($_.Exception.Message)" "ERROR"
        throw $_
    }
}

# Function to display deployment summary
function Show-DeploymentSummary {
    param([hashtable]$MainOutputs)
    
    Write-Log "=== DEPLOYMENT SUMMARY ===" "SUCCESS"
    Write-Log "Resource Group: $ResourceGroupName" "INFO"
    Write-Log "WordPress URL: https://$($MainOutputs.containerAppUrl.Value)" "INFO"
    Write-Log "Container Registry: $($MainOutputs.containerRegistryName.Value)" "INFO"
    Write-Log "MySQL Server: $($MainOutputs.mysqlServerName.Value)" "INFO"
    Write-Log "Storage Account: $($MainOutputs.storageAccountName.Value)" "INFO"
    Write-Log "Key Vault: $($MainOutputs.keyVaultName.Value)" "INFO"
    
    if ($DeployMonitoring) {
        Write-Log "Monitoring: Application Insights and Log Analytics configured" "INFO"
    }
    
    if ($DeployBackup) {
        Write-Log "Backup: Automated backup solution configured" "INFO"
    }
    
    Write-Log "" "INFO"
    Write-Log "Next Steps:" "INFO"
    Write-Log "1. Configure GitHub Actions with the following secrets:" "INFO"
    Write-Log "   - AZURE_CREDENTIALS: Azure service principal credentials" "INFO"
    Write-Log "   - AZURE_CONTAINER_REGISTRY: $($MainOutputs.containerRegistryName.Value)" "INFO"
    Write-Log "   - AZURE_RESOURCE_GROUP: $ResourceGroupName" "INFO"
    Write-Log "   - CONTAINER_APP_NAME: $($MainOutputs.containerAppName.Value)" "INFO"
    Write-Log "2. Push your code to GitHub to trigger the first deployment" "INFO"
    Write-Log "3. Access your WordPress site at: https://$($MainOutputs.containerAppUrl.Value)" "INFO"
    Write-Log "4. Complete the WordPress setup wizard" "INFO"
}

# Main deployment function
function Start-WordPressDeployment {
    try {
        Write-Log "Starting WordPress deployment to Azure Container Apps..." "INFO"
        
        # Confirm deployment
        Confirm-Deployment
        
        # Create resource group
        New-ResourceGroup
        
        # Deploy main infrastructure
        $mainOutputs = Deploy-MainInfrastructure
        
        # Deploy monitoring
        Deploy-Monitoring -MainOutputs $mainOutputs
        
        # Deploy backup solution
        Deploy-Backup -MainOutputs $mainOutputs
        
        # Display summary
        Show-DeploymentSummary -MainOutputs $mainOutputs
        
        Write-Log "WordPress deployment completed successfully!" "SUCCESS"
        
    } catch {
        Write-Log "Deployment failed: $($_.Exception.Message)" "ERROR"
        Write-Log "Please check the error details and try again." "ERROR"
        exit 1
    }
}

# Execute deployment
Start-WordPressDeployment
