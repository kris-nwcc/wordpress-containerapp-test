# WordPress Deployment Security Approaches

This document explains the two security approaches available for deploying WordPress on Azure Container Apps.

## 🔐 Approach 1: Key Vault Deployment (Recommended for Production)

### Overview
This approach stores all sensitive data (passwords) in Azure Key Vault and references them during deployment. No plain text passwords are stored in files or passed as command-line parameters.

### Benefits
- ✅ **Maximum Security**: No plain text passwords anywhere
- ✅ **Audit Trail**: All secret access is logged in Key Vault
- ✅ **RBAC Control**: Fine-grained access control to secrets
- ✅ **Rotation Support**: Easy to rotate secrets without changing code
- ✅ **Compliance**: Meets enterprise security requirements

### Files Used
- `deploy-keyvault.ps1` - Deployment script using Key Vault
- `setup-secrets.ps1` - Script to store secrets in Key Vault
- `parameters-keyvault.json` - Parameter file with Key Vault references

### Usage

#### Step 1: Store Secrets in Key Vault
```powershell
# One-time setup - store passwords securely
.\setup-secrets.ps1 -ResourceGroupName "rg-wordpress" -KeyVaultName "kv-wordpress" -WpAdminPassword (ConvertTo-SecureString "Password123!" -AsPlainText -Force) -DbPassword (ConvertTo-SecureString "DBPass123!" -AsPlainText -Force)
```

#### Step 2: Deploy Using Key Vault
```powershell
# Deploy without any passwords in command line
.\deploy-keyvault.ps1 -ResourceGroupName "rg-wordpress" -WpAdminUser "admin" -WpAdminEmail "admin@domain.com" -KeyVaultName "kv-wordpress" -DeployMonitoring -DeployBackup
```

#### Step 3: Alternative - Use Parameters File
```bash
# Update parameters-keyvault.json with your Key Vault details
az deployment group create \
  --resource-group "rg-wordpress" \
  --template-file "main.bicep" \
  --parameters "@parameters-keyvault.json"
```

### Security Features
- Passwords stored encrypted in Azure Key Vault
- No plain text passwords in deployment files
- No passwords in command history
- Automatic secret rotation support
- RBAC-based access control

---

## ⚠️ Approach 2: Direct Deployment (Development Only)

### Overview
This approach passes passwords directly as SecureString parameters to the deployment script. While more secure than plain text, it's not recommended for production environments.

### Benefits
- ✅ **Simple Setup**: No Key Vault configuration needed
- ✅ **SecureString**: Passwords not stored as plain text in memory
- ✅ **Quick Testing**: Good for development and testing

### Limitations
- ❌ **Command History**: Passwords may appear in PowerShell history
- ❌ **Process Memory**: Passwords exist in process memory during execution
- ❌ **No Audit Trail**: No centralized logging of secret access
- ❌ **No Rotation**: Difficult to rotate secrets without code changes

### Files Used
- `deploy.ps1` - Deployment script with SecureString parameters
- `parameters.json` - Parameter file with plain text values (development only)

### Usage

#### Deploy with SecureString Parameters
```powershell
# Deploy with SecureString parameters (NOT RECOMMENDED for production)
.\deploy.ps1 -ResourceGroupName "rg-wordpress" -WpAdminUser "admin" -WpAdminPassword (ConvertTo-SecureString "Password123!" -AsPlainText -Force) -WpAdminEmail "admin@domain.com" -DbPassword (ConvertTo-SecureString "DBPass123!" -AsPlainText -Force) -DeployMonitoring -DeployBackup
```

### Security Features
- SecureString parameters prevent plain text storage
- Passwords cleared from memory after use
- No passwords in deployment files (when using script)

---

## 🏆 Recommendation

### For Production Environments
**Use Approach 1 (Key Vault Deployment)**
- Maximum security and compliance
- Enterprise-grade secret management
- Audit trails and access controls
- Easy secret rotation

### For Development/Testing
**Either approach is acceptable**
- Approach 1: Better security practices
- Approach 2: Simpler setup for quick testing

### Migration Path
If you start with Approach 2, you can easily migrate to Approach 1:

1. Run `setup-secrets.ps1` to store existing passwords in Key Vault
2. Switch to using `deploy-keyvault.ps1` for future deployments
3. Update CI/CD pipelines to use Key Vault references

---

## 🔧 Implementation Details

### Key Vault Integration
```json
// parameters-keyvault.json
{
  "wpAdminPassword": {
    "reference": {
      "keyVault": {
        "id": "/subscriptions/{id}/resourceGroups/{rg}/providers/Microsoft.KeyVault/vaults/{vault}"
      },
      "secretName": "wp-admin-password"
    }
  }
}
```

### SecureString Handling
```powershell
# Convert SecureString to plain text only when needed
$wpAdminPasswordPlain = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($WpAdminPassword))

# Use for deployment
$parameters = @{ wpAdminPassword = $wpAdminPasswordPlain }

# Immediately clear from memory
$wpAdminPasswordPlain = $null
[System.GC]::Collect()
```

### Memory Management
Both approaches implement proper memory management:
- Passwords converted to plain text only when needed
- Immediate cleanup after use
- Garbage collection to ensure memory is freed

---

## 📋 Security Checklist

### Key Vault Deployment ✅
- [ ] Secrets stored in Azure Key Vault
- [ ] RBAC permissions configured
- [ ] Audit logging enabled
- [ ] No plain text passwords in files
- [ ] No passwords in command history
- [ ] Secret rotation plan in place

### Direct Deployment ⚠️
- [ ] SecureString parameters used
- [ ] Passwords cleared from memory
- [ ] No plain text passwords in files
- [ ] Command history cleared after deployment
- [ ] Development environment only

---

## 🚨 Security Warnings

### Never Do This ❌
```powershell
# DON'T: Plain text passwords in scripts
$password = "Password123!"

# DON'T: Passwords in parameter files for production
"wpAdminPassword": { "value": "Password123!" }

# DON'T: Passwords in environment variables
$env:WP_PASSWORD = "Password123!"
```

### Always Do This ✅
```powershell
# DO: Use SecureString parameters
[SecureString]$WpAdminPassword

# DO: Use Key Vault references
"wpAdminPassword": {
  "reference": {
    "keyVault": { "id": "/subscriptions/..." },
    "secretName": "wp-admin-password"
  }
}

# DO: Clear passwords from memory
$password = $null
[System.GC]::Collect()
```

---

## 📚 Additional Resources

- [Azure Key Vault Documentation](https://docs.microsoft.com/en-us/azure/key-vault/)
- [PowerShell SecureString Best Practices](https://docs.microsoft.com/en-us/powershell/scripting/learn/ps101/09-functions)
- [Azure Bicep Key Vault Integration](https://docs.microsoft.com/en-us/azure/azure-resource-manager/bicep/key-vault-parameter)
- [WordPress Security Best Practices](https://wordpress.org/support/article/hardening-wordpress/)
