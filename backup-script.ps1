# WordPress Backup Script for Azure Container Apps
# This script creates backups of WordPress database and files

param(
    [Parameter(Mandatory=$true)]
    [string]$ResourceGroupName,
    
    [Parameter(Mandatory=$true)]
    [string]$StorageAccountName,
    
    [Parameter(Mandatory=$true)]
    [string]$ContainerName,
    
    [Parameter(Mandatory=$true)]
    [string]$MySQLServerId,
    
    [Parameter(Mandatory=$true)]
    [string]$ContainerAppId,
    
    [Parameter(Mandatory=$false)]
    [string]$BackupRetentionDays = 30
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
        'Az.Storage',
        'Az.ContainerInstance'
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
Import-Module Az.Storage
Import-Module Az.ContainerInstance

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
    Write-Log "Starting WordPress backup process..." "INFO"
    
    # Get current date for backup naming
    $backupDate = Get-Date -Format "yyyyMMdd-HHmmss"
    $backupPrefix = "wordpress-backup-$backupDate"
    
    # Get storage account context
    Write-Log "Connecting to storage account: $StorageAccountName" "INFO"
    $storageAccount = Get-AzStorageAccount -ResourceGroupName $ResourceGroupName -Name $StorageAccountName
    $storageContext = $storageAccount.Context
    
    # Create backup directory structure
    $backupPath = "backups/$backupPrefix"
    
    # 1. Backup WordPress database
    Write-Log "Creating database backup..." "INFO"
    
    # Get MySQL server details
    $mysqlServer = Get-AzResource -ResourceId $MySQLServerId
    $mysqlServerName = $mysqlServer.Name
    
    # Create database backup using mysqldump
    $dbBackupFile = "$backupPath/database-backup.sql"
    
    # Execute mysqldump in the container
    $dbBackupCommand = @"
mysqldump -h $mysqlServerName.mysql.database.azure.com -u wordpress -p'$($env:DB_PASSWORD)' --single-transaction --routines --triggers wordpress > /tmp/database-backup.sql
"@
    
    # Execute command in container app
    Invoke-AzContainerAppCommand -ResourceGroupName $ResourceGroupName -Name $ContainerAppId.Split('/')[-1] -Command $dbBackupCommand
    
    # Download database backup
    $dbBackupContent = Invoke-AzContainerAppCommand -ResourceGroupName $ResourceGroupName -Name $ContainerAppId.Split('/')[-1] -Command "cat /tmp/database-backup.sql"
    
    # Upload to storage
    $dbBackupBlob = Set-AzStorageBlobContent -Container $ContainerName -Blob $dbBackupFile -Content $dbBackupContent -Context $storageContext -Force
    
    Write-Log "Database backup completed: $($dbBackupBlob.Name)" "SUCCESS"
    
    # 2. Backup WordPress files
    Write-Log "Creating files backup..." "INFO"
    
    # Create tar archive of WordPress files
    $filesBackupFile = "$backupPath/files-backup.tar.gz"
    
    $filesBackupCommand = @"
cd /var/www/html
tar -czf /tmp/files-backup.tar.gz wp-content/
"@
    
    # Execute command in container app
    Invoke-AzContainerAppCommand -ResourceGroupName $ResourceGroupName -Name $ContainerAppId.Split('/')[-1] -Command $filesBackupCommand
    
    # Download files backup (this is a simplified approach - in production, you'd want to stream the file)
    $filesBackupContent = Invoke-AzContainerAppCommand -ResourceGroupName $ResourceGroupName -Name $ContainerAppId.Split('/')[-1] -Command "cat /tmp/files-backup.tar.gz"
    
    # Upload to storage
    $filesBackupBlob = Set-AzStorageBlobContent -Container $ContainerName -Blob $filesBackupFile -Content $filesBackupContent -Context $storageContext -Force
    
    Write-Log "Files backup completed: $($filesBackupBlob.Name)" "SUCCESS"
    
    # 3. Create backup manifest
    Write-Log "Creating backup manifest..." "INFO"
    
    $manifest = @{
        BackupDate = $backupDate
        DatabaseBackup = $dbBackupFile
        FilesBackup = $filesBackupFile
        MySQLServerId = $MySQLServerId
        ContainerAppId = $ContainerAppId
        BackupVersion = "1.0"
        CreatedBy = "Azure Automation"
    } | ConvertTo-Json -Depth 3
    
    $manifestFile = "$backupPath/backup-manifest.json"
    $manifestBlob = Set-AzStorageBlobContent -Container $ContainerName -Blob $manifestFile -Content $manifest -Context $storageContext -Force
    
    Write-Log "Backup manifest created: $($manifestBlob.Name)" "SUCCESS"
    
    # 4. Cleanup old backups
    Write-Log "Cleaning up old backups..." "INFO"
    
    $cutoffDate = (Get-Date).AddDays(-$BackupRetentionDays)
    $allBackups = Get-AzStorageBlob -Container $ContainerName -Context $storageContext | Where-Object { $_.Name -like "backups/*" }
    
    foreach ($backup in $allBackups) {
        if ($backup.LastModified -lt $cutoffDate) {
            Remove-AzStorageBlob -Container $ContainerName -Blob $backup.Name -Context $storageContext -Force
            Write-Log "Deleted old backup: $($backup.Name)" "INFO"
        }
    }
    
    # 5. Verify backup integrity
    Write-Log "Verifying backup integrity..." "INFO"
    
    # Check if database backup is valid
    $dbBackupSize = (Get-AzStorageBlob -Container $ContainerName -Blob $dbBackupFile -Context $storageContext).Length
    if ($dbBackupSize -lt 1024) {
        throw "Database backup appears to be too small or corrupted"
    }
    
    # Check if files backup is valid
    $filesBackupSize = (Get-AzStorageBlob -Container $ContainerName -Blob $filesBackupFile -Context $storageContext).Length
    if ($filesBackupSize -lt 1024) {
        throw "Files backup appears to be too small or corrupted"
    }
    
    Write-Log "Backup verification completed successfully" "SUCCESS"
    
    # 6. Send notification (optional)
    Write-Log "WordPress backup completed successfully!" "SUCCESS"
    Write-Log "Backup location: $StorageAccountName/$ContainerName/$backupPath" "INFO"
    Write-Log "Database backup size: $dbBackupSize bytes" "INFO"
    Write-Log "Files backup size: $filesBackupSize bytes" "INFO"
    
} catch {
    Write-Log "Backup failed with error: $($_.Exception.Message)" "ERROR"
    throw $_
} finally {
    # Cleanup temporary files in container
    try {
        Invoke-AzContainerAppCommand -ResourceGroupName $ResourceGroupName -Name $ContainerAppId.Split('/')[-1] -Command "rm -f /tmp/database-backup.sql /tmp/files-backup.tar.gz"
    } catch {
        Write-Log "Warning: Could not cleanup temporary files in container" "WARNING"
    }
}
