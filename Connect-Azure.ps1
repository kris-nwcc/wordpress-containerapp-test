# Azure Authentication Script for WordPress Deployment
# This script handles Azure authentication for all deployment scripts

param(
    [Parameter(Mandatory=$false)]
    [string]$SubscriptionId = "",
    
    [Parameter(Mandatory=$false)]
    [string]$TenantId = "",
    
    [Parameter(Mandatory=$false)]
    [switch]$Force = $false
)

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

# Function to check and handle Azure authentication
function Test-AzureAuthentication {
    try {
        $context = Get-AzContext -ErrorAction Stop
        if ($context) {
            Write-Log "Already authenticated to Azure as: $($context.Account.Id)" "INFO"
            Write-Log "Current subscription: $($context.Subscription.Name)" "INFO"
            Write-Log "Current tenant: $($context.Tenant.Id)" "INFO"
            return $true
        }
    } catch {
        Write-Log "Not authenticated to Azure." "WARNING"
        return $false
    }
}

# Function to connect to Azure
function Connect-ToAzure {
    try {
        Write-Log "Attempting to connect to Azure..." "INFO"
        
        if ($SubscriptionId -and $TenantId) {
            Write-Log "Connecting with specific subscription and tenant..." "INFO"
            Connect-AzAccount -SubscriptionId $SubscriptionId -TenantId $TenantId -ErrorAction Stop
        } elseif ($SubscriptionId) {
            Write-Log "Connecting with specific subscription..." "INFO"
            Connect-AzAccount -SubscriptionId $SubscriptionId -ErrorAction Stop
        } else {
            Write-Log "Connecting to Azure (interactive login)..." "INFO"
            Connect-AzAccount -ErrorAction Stop
        }
        
        Write-Log "Successfully authenticated to Azure" "SUCCESS"
        
        # Display current context
        $context = Get-AzContext
        Write-Log "Connected as: $($context.Account.Id)" "INFO"
        Write-Log "Subscription: $($context.Subscription.Name)" "INFO"
        Write-Log "Tenant: $($context.Tenant.Id)" "INFO"
        
        return $true
    } catch {
        Write-Log "Failed to authenticate to Azure: $($_.Exception.Message)" "ERROR"
        return $false
    }
}

# Function to list available subscriptions
function Show-AvailableSubscriptions {
    try {
        Write-Log "Available subscriptions:" "INFO"
        $subscriptions = Get-AzSubscription
        foreach ($sub in $subscriptions) {
            Write-Log "  - $($sub.Name) ($($sub.Id))" "INFO"
        }
    } catch {
        Write-Log "Could not retrieve subscriptions: $($_.Exception.Message)" "WARNING"
    }
}

# Main execution
try {
    Write-Log "=== Azure Authentication for WordPress Deployment ===" "INFO"
    Write-Log "" "INFO"
    
    # Check if already authenticated
    if ((Test-AzureAuthentication) -and -not $Force) {
        Write-Log "Already authenticated to Azure. Use -Force to re-authenticate." "SUCCESS"
        exit 0
    }
    
    # Connect to Azure
    if (Connect-ToAzure) {
        Write-Log "" "INFO"
        Write-Log "=== AUTHENTICATION SUCCESSFUL ===" "SUCCESS"
        Write-Log "You can now run the WordPress deployment scripts:" "INFO"
        Write-Log "  .\setup-secrets.ps1" "INFO"
        Write-Log "  .\deploy-keyvault.ps1" "INFO"
        Write-Log "  .\deploy.ps1" "INFO"
        Write-Log "" "INFO"
        Write-Log "Available subscriptions:" "INFO"
        Show-AvailableSubscriptions
    } else {
        Write-Log "" "ERROR"
        Write-Log "=== AUTHENTICATION FAILED ===" "ERROR"
        Write-Log "Please try the following:" "ERROR"
        Write-Log "1. Run 'Connect-AzAccount' manually" "ERROR"
        Write-Log "2. Check your Azure credentials" "ERROR"
        Write-Log "3. Ensure you have the required permissions" "ERROR"
        Write-Log "4. Try running this script again" "ERROR"
        exit 1
    }
    
} catch {
    Write-Log "Authentication script failed: $($_.Exception.Message)" "ERROR"
    exit 1
}
