# Install Required PowerShell Modules for WordPress Deployment
# This script installs all required Azure PowerShell modules

param(
    [Parameter(Mandatory=$false)]
    [switch]$Force = $false,
    
    [Parameter(Mandatory=$false)]
    [string]$Scope = "CurrentUser"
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

# Function to check if running as administrator
function Test-Administrator {
    $currentUser = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($currentUser)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

# Function to install required modules
function Install-RequiredModules {
    $requiredModules = @(
        'Az.Accounts',
        'Az.Resources',
        'Az.ContainerRegistry',
        'Az.KeyVault',
        'Az.Storage',
        'Az.ContainerInstance',
        'Az.OperationalInsights',
        'Az.Insights',
        'Az.Automation',
        'Az.RecoveryServices'
    )
    
    Write-Log "Checking and installing required Azure PowerShell modules..." "INFO"
    Write-Log "Installation scope: $Scope" "INFO"
    
    # Check if running as administrator for AllUsers scope
    if ($Scope -eq "AllUsers" -and -not (Test-Administrator)) {
        Write-Log "Installing modules for AllUsers requires administrator privileges." "WARNING"
        Write-Log "Switching to CurrentUser scope instead." "WARNING"
        $Scope = "CurrentUser"
    }
    
    $installedModules = @()
    $failedModules = @()
    
    foreach ($module in $requiredModules) {
        try {
            $moduleInfo = Get-Module -ListAvailable -Name $module -ErrorAction SilentlyContinue
            
            if ($moduleInfo -and -not $Force) {
                Write-Log "Module already installed: $module (Version: $($moduleInfo.Version))" "INFO"
                $installedModules += $module
            } else {
                Write-Log "Installing module: $module" "INFO"
                
                $installParams = @{
                    Name = $module
                    Force = $true
                    AllowClobber = $true
                    Scope = $Scope
                    ErrorAction = 'Stop'
                }
                
                Install-Module @installParams
                Write-Log "Successfully installed module: $module" "SUCCESS"
                $installedModules += $module
            }
        } catch {
            Write-Log "Failed to install module $module : $($_.Exception.Message)" "ERROR"
            $failedModules += $module
        }
    }
    
    # Summary
    Write-Log "=== INSTALLATION SUMMARY ===" "INFO"
    Write-Log "Successfully installed/verified: $($installedModules.Count) modules" "SUCCESS"
    $installedModules | ForEach-Object { Write-Log "  ✓ $_" "SUCCESS" }
    
    if ($failedModules.Count -gt 0) {
        Write-Log "Failed to install: $($failedModules.Count) modules" "ERROR"
        $failedModules | ForEach-Object { Write-Log "  ✗ $_" "ERROR" }
        Write-Log "" "ERROR"
        Write-Log "Manual installation commands:" "ERROR"
        $failedModules | ForEach-Object { Write-Log "  Install-Module -Name $_ -Force -AllowClobber -Scope $Scope" "ERROR" }
    }
    
    return $failedModules.Count -eq 0
}

# Function to test module imports
function Test-ModuleImports {
    Write-Log "Testing module imports..." "INFO"
    
    $testModules = @(
        'Az.Accounts',
        'Az.Resources',
        'Az.ContainerRegistry',
        'Az.KeyVault',
        'Az.Storage'
    )
    
    $importErrors = @()
    
    foreach ($module in $testModules) {
        try {
            Import-Module $module -Force -ErrorAction Stop
            Write-Log "Successfully imported: $module" "SUCCESS"
        } catch {
            Write-Log "Failed to import $module : $($_.Exception.Message)" "ERROR"
            $importErrors += $module
        }
    }
    
    return $importErrors.Count -eq 0
}

# Function to check PowerShell version
function Test-PowerShellVersion {
    $psVersion = $PSVersionTable.PSVersion
    Write-Log "PowerShell version: $psVersion" "INFO"
    
    if ($psVersion.Major -lt 5) {
        Write-Log "PowerShell 5.0 or higher is required for Azure modules." "ERROR"
        Write-Log "Please upgrade PowerShell and try again." "ERROR"
        return $false
    }
    
    return $true
}

# Function to check execution policy
function Test-ExecutionPolicy {
    $executionPolicy = Get-ExecutionPolicy
    Write-Log "Current execution policy: $executionPolicy" "INFO"
    
    if ($executionPolicy -eq 'Restricted') {
        Write-Log "Execution policy is set to Restricted. This may prevent module installation." "WARNING"
        Write-Log "Consider running: Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope CurrentUser" "WARNING"
    }
    
    return $true
}

# Main execution
try {
    Write-Log "=== Azure PowerShell Module Installation ===" "INFO"
    Write-Log "This script will install all required Azure PowerShell modules for WordPress deployment." "INFO"
    Write-Log "" "INFO"
    
    # Check prerequisites
    if (-not (Test-PowerShellVersion)) {
        exit 1
    }
    
    Test-ExecutionPolicy
    
    # Install modules
    $success = Install-RequiredModules
    
    if ($success) {
        Write-Log "" "INFO"
        Write-Log "Testing module imports..." "INFO"
        $importSuccess = Test-ModuleImports
        
        if ($importSuccess) {
            Write-Log "" "INFO"
            Write-Log "=== INSTALLATION COMPLETED SUCCESSFULLY ===" "SUCCESS"
            Write-Log "All required Azure PowerShell modules are now installed and ready to use." "SUCCESS"
            Write-Log "" "INFO"
            Write-Log "You can now run the WordPress deployment scripts:" "INFO"
            Write-Log "  .\setup-secrets.ps1" "INFO"
            Write-Log "  .\deploy-keyvault.ps1" "INFO"
            Write-Log "  .\deploy.ps1" "INFO"
        } else {
            Write-Log "Module installation completed but some modules failed to import." "ERROR"
            Write-Log "Please restart PowerShell and try again." "ERROR"
            exit 1
        }
    } else {
        Write-Log "Some modules failed to install. Please check the errors above." "ERROR"
        exit 1
    }
    
} catch {
    Write-Log "Installation failed with error: $($_.Exception.Message)" "ERROR"
    exit 1
}
