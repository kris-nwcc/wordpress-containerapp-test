# WordPress Deployment Script with Key Vault Integration
# This script handles the complete deployment process including Key Vault setup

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
        'Az.ContainerRegistry',
        'Az.KeyVault'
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

# Function to deploy initial infrastructure (without Key Vault secrets)
function Deploy-InitialInfrastructure {
    Write-Log "Deploying initial infrastructure..." "INFO"
    
    try {
        # Convert SecureString to plain text for initial deployment
        $wpAdminPasswordPlain = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($WpAdminPassword))
        $dbPasswordPlain = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($DbPassword))
        
        # Create parameters object for initial deployment
        $parameters = @{
            appName = "wordpress-$Environment"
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
            -Name "wordpress-initial-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
        
        Write-Log "Initial infrastructure deployed successfully" "SUCCESS"
        
        # Clear plain text passwords from memory
        $wpAdminPasswordPlain = $null
        $dbPasswordPlain = $null
        [System.GC]::Collect()
        
        # Return deployment outputs
        return $deployment.Outputs
    } catch {
        Write-Log "Failed to deploy initial infrastructure: $($_.Exception.Message)" "ERROR"
        throw $_
    }
}

# Function to configure Key Vault access
function Set-KeyVaultAccess {
    param([string]$KeyVaultName)
    
    Write-Log "Configuring Key Vault access permissions..." "INFO"
    
    try {
        # Get current user information
        $context = Get-AzContext
        $accountId = $context.Account.Id
        
        # Try to get user information
        try {
            $user = Get-AzADUser -UserPrincipalName $accountId -ErrorAction SilentlyContinue
            if ($user) {
                $principalId = $user.Id
                $principalName = $user.DisplayName
            } else {
                # Fallback to using the account ID directly
                $principalId = $accountId
                $principalName = $accountId
            }
        } catch {
            $principalId = $accountId
            $principalName = $accountId
        }
        
        # Assign Key Vault Secrets Officer role
        $secretsOfficerRoleId = "b86a8fe4-44ce-4948-aee5-eccb2c155cd7"
        
        try {
            New-AzRoleAssignment -Scope "/subscriptions/$(Get-AzContext).Subscription.Id/resourceGroups/$ResourceGroupName/providers/Microsoft.KeyVault/vaults/$KeyVaultName" -ObjectId $principalId -RoleDefinitionId $secretsOfficerRoleId -ErrorAction SilentlyContinue
            Write-Log "Key Vault access permissions configured successfully" "SUCCESS"
        } catch {
            Write-Log "Role assignment may already exist, continuing..." "WARNING"
        }
        
        return $true
    } catch {
        Write-Log "Failed to configure Key Vault access: $($_.Exception.Message)" "ERROR"
        return $false
    }
}

# Function to setup Key Vault secrets
function Set-KeyVaultSecrets {
    param(
        [string]$KeyVaultName,
        [SecureString]$WpAdminPassword,
        [SecureString]$DbPassword
    )
    
    Write-Log "Setting up Key Vault secrets..." "INFO"
    
    try {
        # Convert SecureString to plain text for Key Vault storage
        $wpAdminPasswordPlain = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($WpAdminPassword))
        $dbPasswordPlain = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($DbPassword))
        
        # Set WordPress admin password secret
        Write-Log "Setting WordPress admin password secret..." "INFO"
        Set-AzKeyVaultSecret -VaultName $KeyVaultName -Name "wp-admin-password" -SecretValue (ConvertTo-SecureString $wpAdminPasswordPlain -AsPlainText -Force)
        Write-Log "WordPress admin password secret set successfully" "SUCCESS"
        
        # Set database password secret
        Write-Log "Setting database password secret..." "INFO"
        Set-AzKeyVaultSecret -VaultName $KeyVaultName -Name "db-password" -SecretValue (ConvertTo-SecureString $dbPasswordPlain -AsPlainText -Force)
        Write-Log "Database password secret set successfully" "SUCCESS"
        
        # Clear plain text passwords from memory
        $wpAdminPasswordPlain = $null
        $dbPasswordPlain = $null
        [System.GC]::Collect()
        
        return $true
    } catch {
        Write-Log "Failed to setup Key Vault secrets: $($_.Exception.Message)" "ERROR"
        return $false
    }
}

# Function to redeploy with Key Vault references
function Deploy-WithKeyVaultReferences {
    param([string]$KeyVaultName)
    
    Write-Log "Redeploying with Key Vault references..." "INFO"
    
    try {
        # Get Key Vault resource ID
        $keyVaultId = "/subscriptions/$(Get-AzContext).Subscription.Id/resourceGroups/$ResourceGroupName/providers/Microsoft.KeyVault/vaults/$KeyVaultName"
        
        # Create parameters object with Key Vault references
        $parameters = @{
            appName = "wordpress-$Environment"
            location = $Location
            environment = $Environment
            wpAdminUser = $WpAdminUser
            wpAdminEmail = $WpAdminEmail
            domainName = $DomainName
            sslThumbprint = ""
            # Key Vault references for passwords
            wpAdminPassword = @{
                reference = @{
                    keyVault = @{
                        id = $keyVaultId
                    }
                    secretName = "wp-admin-password"
                }
            }
            dbPassword = @{
                reference = @{
                    keyVault = @{
                        id = $keyVaultId
                    }
                    secretName = "db-password"
                }
            }
        }
        
        # Redeploy with Key Vault references
        $deployment = New-AzResourceGroupDeployment `
            -ResourceGroupName $ResourceGroupName `
            -TemplateFile "main.bicep" `
            -TemplateParameterObject $parameters `
            -Name "wordpress-keyvault-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
        
        Write-Log "Redeployment with Key Vault references completed successfully" "SUCCESS"
        
        # Return deployment outputs
        return $deployment.Outputs
    } catch {
        Write-Log "Failed to redeploy with Key Vault references: $($_.Exception.Message)" "ERROR"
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
            appName = "wordpress-$Environment"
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
            appName = "wordpress-$Environment"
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
        Write-Log "Starting WordPress deployment with Key Vault integration..." "INFO"
        
        # Install required modules
        Install-RequiredModules
        
        # Import required modules
        Import-Module Az.Accounts
        Import-Module Az.Resources
        Import-Module Az.ContainerRegistry
        Import-Module Az.KeyVault
        
        # Check Azure authentication
        if (-not (Test-AzureAuthentication)) {
            Write-Log "Azure authentication failed. Please login and try again." "ERROR"
            exit 1
        }
        
        # Create resource group
        New-ResourceGroup
        
        # Deploy initial infrastructure (creates Key Vault)
        $mainOutputs = Deploy-InitialInfrastructure
        
        # Get Key Vault name from outputs
        $keyVaultName = $mainOutputs.keyVaultName.Value
        
        # Configure Key Vault access
        if (-not (Set-KeyVaultAccess -KeyVaultName $keyVaultName)) {
            Write-Log "Failed to configure Key Vault access. Please check permissions." "ERROR"
            exit 1
        }
        
        # Setup Key Vault secrets
        if (-not (Set-KeyVaultSecrets -KeyVaultName $keyVaultName -WpAdminPassword $WpAdminPassword -DbPassword $DbPassword)) {
            Write-Log "Failed to setup Key Vault secrets. Please check permissions." "ERROR"
            exit 1
        }
        
        # Redeploy with Key Vault references
        $finalOutputs = Deploy-WithKeyVaultReferences -KeyVaultName $keyVaultName
        
        # Deploy monitoring
        Deploy-Monitoring -MainOutputs $finalOutputs
        
        # Deploy backup solution
        Deploy-Backup -MainOutputs $finalOutputs
        
        # Display summary
        Show-DeploymentSummary -MainOutputs $finalOutputs
        
        Write-Log "WordPress deployment with Key Vault integration completed successfully!" "SUCCESS"
        
    } catch {
        Write-Log "Deployment failed: $($_.Exception.Message)" "ERROR"
        Write-Log "Please check the error details and try again." "ERROR"
        exit 1
    }
}

# Execute deployment
Start-WordPressDeployment
