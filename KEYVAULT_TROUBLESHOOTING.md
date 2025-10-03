# Key Vault Troubleshooting Guide

This guide helps resolve common Key Vault access and permission issues when deploying WordPress on Azure Container Apps.

## 🔍 Common Key Vault Errors

### Error: "Invalid issuer" or "Unauthorized"

**Error Message:**
```
AKV10032: Invalid issuer. Expected one of https://sts.windows.net/tenant-id-1/, 
https://sts.windows.net/tenant-id-2/, found https://sts.windows.net/tenant-id-3/.
```

**Cause:** Your current tenant ID doesn't match the expected tenant IDs for the Key Vault.

**Solution:**
1. **Configure Key Vault Access:**
   ```powershell
   .\Configure-KeyVaultAccess.ps1 -ResourceGroupName "your-rg" -KeyVaultName "your-kv"
   ```

2. **Manual Configuration in Azure Portal:**
   - Go to your Key Vault in Azure Portal
   - Navigate to "Access control (IAM)"
   - Click "Add" → "Add role assignment"
   - Select "Key Vault Secrets Officer" role
   - Add your user account

### Error: "Access denied" or "Forbidden"

**Error Message:**
```
Operation returned an invalid status code 'Unauthorized'
Code: Unauthorized
```

**Cause:** Insufficient permissions to access Key Vault.

**Solution:**
1. **Check your permissions:**
   ```powershell
   # Check current user
   Get-AzContext
   
   # Check Key Vault access
   Get-AzKeyVault -ResourceGroupName "your-rg" -VaultName "your-kv"
   ```

2. **Assign proper roles:**
   ```powershell
   # Assign Key Vault Secrets Officer role
   New-AzRoleAssignment -Scope "/subscriptions/your-subscription-id/resourceGroups/your-rg/providers/Microsoft.KeyVault/vaults/your-kv" -ObjectId "your-user-id" -RoleDefinitionId "b86a8fe4-44ce-4948-aee5-eccb2c155cd7"
   ```

### Error: "Key Vault not found"

**Error Message:**
```
The specified vault does not exist or was deleted
```

**Cause:** Key Vault doesn't exist or you're looking in the wrong resource group.

**Solution:**
1. **Check if Key Vault exists:**
   ```powershell
   Get-AzKeyVault -ResourceGroupName "your-rg" -VaultName "your-kv"
   ```

2. **List all Key Vaults:**
   ```powershell
   Get-AzKeyVault
   ```

3. **Create Key Vault if missing:**
   ```powershell
   New-AzKeyVault -ResourceGroupName "your-rg" -VaultName "your-kv" -Location "East US"
   ```

## 🛠️ Troubleshooting Steps

### Step 1: Verify Authentication

```powershell
# Check if you're logged in
Get-AzContext

# If not logged in, connect
Connect-AzAccount

# Check your subscription
Get-AzSubscription
```

### Step 2: Check Key Vault Access

```powershell
# List Key Vaults you have access to
Get-AzKeyVault

# Check specific Key Vault
Get-AzKeyVault -ResourceGroupName "your-rg" -VaultName "your-kv"

# Test secret access
Get-AzKeyVaultSecret -VaultName "your-kv" -Name "test-secret" -ErrorAction SilentlyContinue
```

### Step 3: Configure Permissions

```powershell
# Run the access configuration script
.\Configure-KeyVaultAccess.ps1 -ResourceGroupName "your-rg" -KeyVaultName "your-kv"

# Or configure manually
# 1. Go to Azure Portal
# 2. Navigate to your Key Vault
# 3. Go to Access control (IAM)
# 4. Add your user with "Key Vault Secrets Officer" role
```

### Step 4: Test Secret Operations

```powershell
# Test setting a secret
Set-AzKeyVaultSecret -VaultName "your-kv" -Name "test-secret" -SecretValue (ConvertTo-SecureString "test-value" -AsPlainText -Force)

# Test getting a secret
Get-AzKeyVaultSecret -VaultName "your-kv" -Name "test-secret"

# Clean up test secret
Remove-AzKeyVaultSecret -VaultName "your-kv" -Name "test-secret" -Force
```

## 🔧 Advanced Troubleshooting

### Cross-Tenant Issues

If you're working across multiple tenants:

```powershell
# Connect to specific tenant
Connect-AzAccount -TenantId "your-tenant-id"

# Or use the authentication script
.\Connect-Azure.ps1 -TenantId "your-tenant-id"
```

### Service Principal Issues

If using a service principal:

```powershell
# Connect with service principal
$credential = Get-Credential
Connect-AzAccount -ServicePrincipal -Credential $credential -TenantId "your-tenant-id"

# Configure access for service principal
.\Configure-KeyVaultAccess.ps1 -ResourceGroupName "your-rg" -KeyVaultName "your-kv" -ServicePrincipalId "your-sp-id"
```

### Network Access Issues

If Key Vault has network restrictions:

```powershell
# Check Key Vault network rules
$kv = Get-AzKeyVault -ResourceGroupName "your-rg" -VaultName "your-kv"
$kv.NetworkAcls

# Temporarily allow all networks (for testing)
Update-AzKeyVaultNetworkRuleSet -VaultName "your-kv" -ResourceGroupName "your-rg" -DefaultAction Allow
```

## 📋 Required Permissions

### For Key Vault Operations

**Minimum Required Roles:**
- **Key Vault Secrets Officer** - For secret operations
- **Key Vault Reader** - For reading Key Vault properties

**PowerShell Commands:**
```powershell
# Assign Key Vault Secrets Officer role
New-AzRoleAssignment -Scope "/subscriptions/your-subscription-id/resourceGroups/your-rg/providers/Microsoft.KeyVault/vaults/your-kv" -ObjectId "your-user-id" -RoleDefinitionId "b86a8fe4-44ce-4948-aee5-eccb2c155cd7"

# Assign Key Vault Reader role
New-AzRoleAssignment -Scope "/subscriptions/your-subscription-id/resourceGroups/your-rg/providers/Microsoft.KeyVault/vaults/your-kv" -ObjectId "your-user-id" -RoleDefinitionId "21090545-7ca7-4776-b22c-e363652d74d2"
```

### For Resource Group Operations

**Minimum Required Roles:**
- **Contributor** - For creating resources
- **User Access Administrator** - For assigning roles

## 🚨 Emergency Access

### If You're Locked Out

1. **Use Azure Portal:**
   - Go to your Key Vault
   - Navigate to "Access policies" or "Access control (IAM)"
   - Add your user with appropriate permissions

2. **Use Azure CLI:**
   ```bash
   # Login to Azure
   az login
   
   # Set Key Vault access policy
   az keyvault set-policy --name "your-kv" --object-id "your-user-id" --secret-permissions get list set delete
   ```

3. **Contact Azure Support:**
   - If you're completely locked out
   - Provide your subscription ID and Key Vault name
   - Request emergency access restoration

## 🔍 Diagnostic Commands

### Check Key Vault Status

```powershell
# Get Key Vault details
$kv = Get-AzKeyVault -ResourceGroupName "your-rg" -VaultName "your-kv"
$kv | Select-Object VaultName, ResourceGroupName, Location, Sku, EnabledForTemplateDeployment

# Check access policies
Get-AzKeyVaultAccessPolicy -VaultName "your-kv" -ResourceGroupName "your-rg"

# Check RBAC assignments
Get-AzRoleAssignment -Scope "/subscriptions/your-subscription-id/resourceGroups/your-rg/providers/Microsoft.KeyVault/vaults/your-kv"
```

### Check Your Permissions

```powershell
# Check your current context
Get-AzContext | Select-Object Account, Subscription, Tenant

# Check your roles
Get-AzRoleAssignment -SignInName "your-email@domain.com"

# Check Key Vault permissions
Get-AzKeyVault -ResourceGroupName "your-rg" -VaultName "your-kv" -ErrorAction SilentlyContinue
```

## 📞 Getting Help

### Common Solutions

1. **Run the access configuration script:**
   ```powershell
   .\Configure-KeyVaultAccess.ps1 -ResourceGroupName "your-rg" -KeyVaultName "your-kv"
   ```

2. **Check the deployment guide:**
   - Review the Key Vault configuration steps
   - Ensure you're using the correct resource group and Key Vault name

3. **Verify your Azure subscription:**
   - Make sure you're in the correct subscription
   - Check that the Key Vault exists in the specified resource group

### When to Contact Support

- Key Vault is completely inaccessible
- Cross-tenant authentication issues
- Network access problems
- Soft delete recovery issues

### Useful Resources

- [Azure Key Vault Documentation](https://docs.microsoft.com/en-us/azure/key-vault/)
- [Key Vault RBAC Guide](https://docs.microsoft.com/en-us/azure/key-vault/general/rbac-guide)
- [Key Vault Access Policies](https://docs.microsoft.com/en-us/azure/key-vault/general/assign-access-policy)
- [Azure PowerShell Key Vault Cmdlets](https://docs.microsoft.com/en-us/powershell/module/az.keyvault/)
