# Setup Key Vault Secrets for WordPress Deployment
# This script creates the necessary secrets in Azure Key Vault for secure deployment

param(
    [Parameter(Mandatory=$true)]
    [string]$ResourceGroupName,
    
    [Parameter(Mandatory=$true)]
    [string]$KeyVaultName,
    
    [Parameter(Mandatory=$true)]
    [SecureString]$WpAdminPassword,
    
    [Parameter(Mandatory=$true)]
    [SecureString]$DbPassword,
    
    [Parameter(Mandatory=$false)]
    [string]$Location = "East US"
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
        'Az.KeyVault',
        'Az.Accounts'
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
Import-Module Az.KeyVault
Import-Module Az.Accounts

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

try {
    Write-Log "Setting up Key Vault secrets for WordPress deployment..." "INFO"
    
    # Check if Key Vault exists
    try {
        Get-AzKeyVault -ResourceGroupName $ResourceGroupName -VaultName $KeyVaultName | Out-Null
        Write-Log "Key Vault found: $KeyVaultName" "INFO"
    } catch {
        Write-Log "Key Vault not found. Creating Key Vault: $KeyVaultName" "INFO"
        
        # Create Key Vault
        New-AzKeyVault -ResourceGroupName $ResourceGroupName -VaultName $KeyVaultName -Location $Location -EnabledForTemplateDeployment
        
        Write-Log "Key Vault created successfully: $KeyVaultName" "SUCCESS"
    }
    
    # Convert SecureString to plain text for Key Vault storage
    $wpAdminPasswordPlain = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($WpAdminPassword))
    $dbPasswordPlain = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($DbPassword))
    
    # Set WordPress admin password secret
    Write-Log "Setting WordPress admin password secret..." "INFO"
    try {
        Set-AzKeyVaultSecret -VaultName $KeyVaultName -Name "wp-admin-password" -SecretValue (ConvertTo-SecureString $wpAdminPasswordPlain -AsPlainText -Force)
        Write-Log "WordPress admin password secret set successfully" "SUCCESS"
    } catch {
        if ($_.Exception.Message -like "*Unauthorized*" -or $_.Exception.Message -like "*Invalid issuer*") {
            Write-Log "Key Vault access denied. This is likely a permissions issue." "ERROR"
            Write-Log "Please run the following script to configure Key Vault access:" "ERROR"
            Write-Log "  .\Configure-KeyVaultAccess.ps1 -ResourceGroupName '$ResourceGroupName' -KeyVaultName '$KeyVaultName'" "ERROR"
            Write-Log "" "ERROR"
            Write-Log "Alternatively, you can manually configure Key Vault permissions in the Azure portal:" "ERROR"
            Write-Log "1. Go to your Key Vault in the Azure portal" "ERROR"
            Write-Log "2. Navigate to Access policies or Access control (IAM)" "ERROR"
            Write-Log "3. Add your user with 'Key Vault Secrets Officer' role" "ERROR"
            throw "Key Vault access denied. Please configure permissions first."
        } else {
            Write-Log "Failed to set WordPress admin password secret: $($_.Exception.Message)" "ERROR"
            throw $_
        }
    }
    
    # Set database password secret
    Write-Log "Setting database password secret..." "INFO"
    try {
        Set-AzKeyVaultSecret -VaultName $KeyVaultName -Name "db-password" -SecretValue (ConvertTo-SecureString $dbPasswordPlain -AsPlainText -Force)
        Write-Log "Database password secret set successfully" "SUCCESS"
    } catch {
        if ($_.Exception.Message -like "*Unauthorized*" -or $_.Exception.Message -like "*Invalid issuer*") {
            Write-Log "Key Vault access denied. This is likely a permissions issue." "ERROR"
            Write-Log "Please run the following script to configure Key Vault access:" "ERROR"
            Write-Log "  .\Configure-KeyVaultAccess.ps1 -ResourceGroupName '$ResourceGroupName' -KeyVaultName '$KeyVaultName'" "ERROR"
            Write-Log "" "ERROR"
            Write-Log "Alternatively, you can manually configure Key Vault permissions in the Azure portal:" "ERROR"
            Write-Log "1. Go to your Key Vault in the Azure portal" "ERROR"
            Write-Log "2. Navigate to Access policies or Access control (IAM)" "ERROR"
            Write-Log "3. Add your user with 'Key Vault Secrets Officer' role" "ERROR"
            throw "Key Vault access denied. Please configure permissions first."
        } else {
            Write-Log "Failed to set database password secret: $($_.Exception.Message)" "ERROR"
            throw $_
        }
    }
    
    # Clear plain text passwords from memory
    $wpAdminPasswordPlain = $null
    $dbPasswordPlain = $null
    [System.GC]::Collect()
    
    Write-Log "Key Vault secrets setup completed successfully!" "SUCCESS"
    Write-Log "You can now use the parameters-secure.json file for deployment" "INFO"
    
} catch {
    Write-Log "Failed to setup Key Vault secrets: $($_.Exception.Message)" "ERROR"
    throw $_
}
