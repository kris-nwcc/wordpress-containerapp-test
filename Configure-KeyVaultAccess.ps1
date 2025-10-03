# Configure Key Vault Access Permissions
# This script configures proper RBAC permissions for Key Vault access

param(
    [Parameter(Mandatory=$true)]
    [string]$ResourceGroupName,
    
    [Parameter(Mandatory=$true)]
    [string]$KeyVaultName,
    
    [Parameter(Mandatory=$false)]
    [string]$UserPrincipalName = "",
    
    [Parameter(Mandatory=$false)]
    [string]$ServicePrincipalId = "",
    
    [Parameter(Mandatory=$false)]
    [switch]$UseCurrentUser = $true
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
        'Az.KeyVault',
        'Az.Resources'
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

# Function to get current user information
function Get-CurrentUserInfo {
    try {
        $context = Get-AzContext
        $accountId = $context.Account.Id
        
        # Try to get user information
        try {
            $user = Get-AzADUser -UserPrincipalName $accountId -ErrorAction SilentlyContinue
            if ($user) {
                return @{
                    Id = $user.Id
                    Type = "User"
                    Name = $user.DisplayName
                }
            }
        } catch {
            # If not a user, might be a service principal
            try {
                $sp = Get-AzADServicePrincipal -ApplicationId $accountId -ErrorAction SilentlyContinue
                if ($sp) {
                    return @{
                        Id = $sp.Id
                        Type = "ServicePrincipal"
                        Name = $sp.DisplayName
                    }
                }
            } catch {
                # Fallback to using the account ID directly
                return @{
                    Id = $accountId
                    Type = "Unknown"
                    Name = $accountId
                }
            }
        }
        
        # Fallback
        return @{
            Id = $accountId
            Type = "Unknown"
            Name = $accountId
        }
    } catch {
        Write-Log "Could not determine current user information: $($_.Exception.Message)" "WARNING"
        return $null
    }
}

# Function to assign Key Vault RBAC roles
function Set-KeyVaultRbacPermissions {
    param(
        [string]$PrincipalId,
        [string]$PrincipalType,
        [string]$PrincipalName
    )
    
    try {
        Write-Log "Configuring Key Vault RBAC permissions for: $PrincipalName ($PrincipalType)" "INFO"
        
        # Key Vault Secrets Officer role
        $secretsOfficerRoleId = "b86a8fe4-44ce-4948-aee5-eccb2c155cd7"
        
        # Check if role assignment already exists
        $existingAssignment = Get-AzRoleAssignment -Scope "/subscriptions/$(Get-AzContext).Subscription.Id/resourceGroups/$ResourceGroupName/providers/Microsoft.KeyVault/vaults/$KeyVaultName" -ObjectId $PrincipalId -RoleDefinitionId $secretsOfficerRoleId -ErrorAction SilentlyContinue
        
        if ($existingAssignment) {
            Write-Log "Role assignment already exists for $PrincipalName" "INFO"
        } else {
            # Create role assignment
            New-AzRoleAssignment -Scope "/subscriptions/$(Get-AzContext).Subscription.Id/resourceGroups/$ResourceGroupName/providers/Microsoft.KeyVault/vaults/$KeyVaultName" -ObjectId $PrincipalId -RoleDefinitionId $secretsOfficerRoleId -ErrorAction Stop
            Write-Log "Successfully assigned Key Vault Secrets Officer role to $PrincipalName" "SUCCESS"
        }
        
        return $true
    } catch {
        Write-Log "Failed to assign Key Vault RBAC permissions: $($_.Exception.Message)" "ERROR"
        return $false
    }
}

# Function to configure Key Vault access policies (fallback)
function Set-KeyVaultAccessPolicies {
    param(
        [string]$PrincipalId,
        [string]$PrincipalType,
        [string]$PrincipalName
    )
    
    try {
        Write-Log "Configuring Key Vault access policies for: $PrincipalName ($PrincipalType)" "INFO"
        
        # Get current access policies
        $keyVault = Get-AzKeyVault -ResourceGroupName $ResourceGroupName -VaultName $KeyVaultName
        
        # Create access policy
        $accessPolicy = @{
            ObjectId = $PrincipalId
            Permissions = @{
                Keys = @('Get', 'List', 'Create', 'Delete', 'Update', 'Import', 'Backup', 'Restore', 'Recover')
                Secrets = @('Get', 'List', 'Set', 'Delete', 'Backup', 'Restore', 'Recover')
                Certificates = @('Get', 'List', 'Create', 'Delete', 'Update', 'Import', 'Backup', 'Restore', 'Recover')
            }
        }
        
        # Update Key Vault with new access policy
        Set-AzKeyVaultAccessPolicy -ResourceGroupName $ResourceGroupName -VaultName $KeyVaultName -ObjectId $PrincipalId -PermissionsToKeys $accessPolicy.Permissions.Keys -PermissionsToSecrets $accessPolicy.Permissions.Secrets -PermissionsToCertificates $accessPolicy.Permissions.Certificates
        
        Write-Log "Successfully configured Key Vault access policies for $PrincipalName" "SUCCESS"
        return $true
    } catch {
        Write-Log "Failed to configure Key Vault access policies: $($_.Exception.Message)" "ERROR"
        return $false
    }
}

# Main execution
try {
    Write-Log "=== Key Vault Access Configuration ===" "INFO"
    Write-Log "This script configures proper access permissions for Key Vault." "INFO"
    Write-Log "" "INFO"
    
    # Install required modules
    Install-RequiredModules
    
    # Import required modules
    Import-Module Az.Accounts
    Import-Module Az.KeyVault
    Import-Module Az.Resources
    
    # Check Azure authentication
    if (-not (Test-AzureAuthentication)) {
        Write-Log "Azure authentication failed. Please login and try again." "ERROR"
        exit 1
    }
    
    # Get current user information
    $userInfo = Get-CurrentUserInfo
    if (-not $userInfo) {
        Write-Log "Could not determine current user information. Please specify UserPrincipalName or ServicePrincipalId." "ERROR"
        exit 1
    }
    
    Write-Log "Current user: $($userInfo.Name) ($($userInfo.Type))" "INFO"
    Write-Log "User ID: $($userInfo.Id)" "INFO"
    
    # Determine principal to configure
    $principalId = $userInfo.Id
    $principalType = $userInfo.Type
    $principalName = $userInfo.Name
    
    if ($UserPrincipalName) {
        try {
            $user = Get-AzADUser -UserPrincipalName $UserPrincipalName
            $principalId = $user.Id
            $principalType = "User"
            $principalName = $user.DisplayName
            Write-Log "Using specified user: $principalName" "INFO"
        } catch {
            Write-Log "Could not find user: $UserPrincipalName" "ERROR"
            exit 1
        }
    }
    
    if ($ServicePrincipalId) {
        try {
            $sp = Get-AzADServicePrincipal -ObjectId $ServicePrincipalId
            $principalId = $sp.Id
            $principalType = "ServicePrincipal"
            $principalName = $sp.DisplayName
            Write-Log "Using specified service principal: $principalName" "INFO"
        } catch {
            Write-Log "Could not find service principal: $ServicePrincipalId" "ERROR"
            exit 1
        }
    }
    
    # Try RBAC first (preferred method)
    Write-Log "Attempting to configure RBAC permissions..." "INFO"
    $rbacSuccess = Set-KeyVaultRbacPermissions -PrincipalId $principalId -PrincipalType $principalType -PrincipalName $principalName
    
    if (-not $rbacSuccess) {
        Write-Log "RBAC configuration failed. Trying access policies..." "WARNING"
        $accessPolicySuccess = Set-KeyVaultAccessPolicies -PrincipalId $principalId -PrincipalType $principalType -PrincipalName $principalName
        
        if (-not $accessPolicySuccess) {
            Write-Log "Both RBAC and access policy configuration failed." "ERROR"
            Write-Log "Please manually configure Key Vault permissions in the Azure portal." "ERROR"
            exit 1
        }
    }
    
    Write-Log "" "INFO"
    Write-Log "=== Key Vault Access Configuration Completed ===" "SUCCESS"
    Write-Log "You can now run the setup-secrets.ps1 script." "INFO"
    
} catch {
    Write-Log "Key Vault access configuration failed: $($_.Exception.Message)" "ERROR"
    exit 1
}
