# WordPress on Azure Container Apps - Deployment Guide

This guide provides step-by-step instructions for deploying WordPress on Azure Container Apps using Bicep templates and GitHub Actions for automated updates.

## Architecture Overview

- **Azure Container Apps**: Hosts the WordPress application
- **Azure Database for MySQL Flexible Server**: Database backend
- **Azure Container Registry**: Stores custom WordPress images
- **Azure Storage Account**: File storage for uploads
- **Azure Key Vault**: Secure storage for secrets
- **Redis**: Object caching for performance
- **GitHub Actions**: Automated deployment and updates

## Prerequisites

1. **Azure CLI** installed and configured
2. **GitHub repository** with Actions enabled
3. **Azure subscription** with appropriate permissions
4. **Docker** installed locally (for testing)
5. **PowerShell 5.0+** with required Azure modules

### PowerShell Module Installation

Before running any deployment scripts, install the required Azure PowerShell modules:

```powershell
# Option 1: Run the automated module installer
.\Install-RequiredModules.ps1

# Option 2: Install modules manually
Install-Module -Name Az.Accounts, Az.Resources, Az.ContainerRegistry, Az.KeyVault, Az.Storage, Az.ContainerInstance -Force -AllowClobber -Scope CurrentUser

# Option 3: Install all Azure modules (recommended for development)
Install-Module -Name Az -Force -AllowClobber -Scope CurrentUser
```

### Azure Authentication

Before running any deployment scripts, authenticate with Azure:

```powershell
# Option 1: Run the automated authentication script
.\Connect-Azure.ps1

# Option 2: Connect manually
Connect-AzAccount

# Option 3: Connect with specific subscription
.\Connect-Azure.ps1 -SubscriptionId "your-subscription-id"

# Option 4: Force re-authentication
.\Connect-Azure.ps1 -Force
```

## Step 1: Azure Resource Group Setup

```bash
# Create resource group
az group create \
  --name "rg-wordpress-prod" \
  --location "East US"

# Set as default resource group
az configure --defaults group=rg-wordpress-prod
```

## Step 2: Deploy Infrastructure with Bicep

You have two deployment options:

### Option A: Key Vault Deployment (Recommended for Production)

#### 2.1 Complete Key Vault Deployment (Recommended)

Use the comprehensive deployment script that handles everything automatically:

```powershell
# Complete deployment with Key Vault integration
.\deploy-with-keyvault.ps1 -ResourceGroupName "rg-wordpress-prod" -WpAdminUser "admin" -WpAdminPassword (ConvertTo-SecureString "YourSecurePassword123!" -AsPlainText -Force) -WpAdminEmail "admin@yourdomain.com" -DbPassword (ConvertTo-SecureString "YourSecureDBPassword123!" -AsPlainText -Force) -DeployMonitoring -DeployBackup
```

#### 2.2 Manual Step-by-Step Deployment (Alternative)

If you prefer manual control over each step:

```powershell
# Step 1: Deploy initial infrastructure (creates Key Vault)
.\deploy.ps1 -ResourceGroupName "rg-wordpress-prod" -WpAdminUser "admin" -WpAdminPassword (ConvertTo-SecureString "YourSecurePassword123!" -AsPlainText -Force) -WpAdminEmail "admin@yourdomain.com" -DbPassword (ConvertTo-SecureString "YourSecureDBPassword123!" -AsPlainText -Force) -DeployMonitoring -DeployBackup

# Step 2: Configure Key Vault access
.\Configure-KeyVaultAccess.ps1 -ResourceGroupName "rg-wordpress-prod" -KeyVaultName "kv-wordpress-prod"

# Step 3: Setup Key Vault secrets
.\setup-secrets.ps1 -ResourceGroupName "rg-wordpress-prod" -KeyVaultName "kv-wordpress-prod" -WpAdminPassword (ConvertTo-SecureString "YourSecurePassword123!" -AsPlainText -Force) -DbPassword (ConvertTo-SecureString "YourSecureDBPassword123!" -AsPlainText -Force)

# Step 4: Redeploy with Key Vault references
az deployment group create \
  --resource-group "rg-wordpress-prod" \
  --template-file "main.bicep" \
  --parameters "@parameters-keyvault.json"
```

#### 2.3 Alternative: Deploy Using Parameters File

```bash
# Update parameters-keyvault.json with your Key Vault details first
az deployment group create \
  --resource-group "rg-wordpress-prod" \
  --template-file "main.bicep" \
  --parameters "@parameters-keyvault.json"
```

### Option B: Direct Deployment (Development Only)

#### 2.1 Deploy with Plain Text Passwords

**⚠️ WARNING: Only use this for development/testing!**

```powershell
# Deploy with plain text passwords (NOT RECOMMENDED for production)
.\deploy.ps1 -ResourceGroupName "rg-wordpress-prod" -WpAdminUser "admin" -WpAdminPassword (ConvertTo-SecureString "Password123!" -AsPlainText -Force) -WpAdminEmail "admin@domain.com" -DbPassword (ConvertTo-SecureString "DBPass123!" -AsPlainText -Force)
```

### 2.4 Deploy Infrastructure

```bash
# Deploy the Bicep template
az deployment group create \
  --resource-group "rg-wordpress-prod" \
  --template-file "main.bicep" \
  --parameters "@parameters.json"
```

### 2.3 Capture Output Values

After deployment, capture these values for GitHub Secrets:

```bash
# Get Container Registry name
az deployment group show \
  --resource-group "rg-wordpress-prod" \
  --name "main" \
  --query "properties.outputs.containerRegistryName.value" -o tsv

# Get Container App name
az deployment group show \
  --resource-group "rg-wordpress-prod" \
  --name "main" \
  --query "properties.outputs.containerAppName.value" -o tsv

# Get Application Insights key
az deployment group show \
  --resource-group "rg-wordpress-prod" \
  --name "main" \
  --query "properties.outputs.appInsightsInstrumentationKey.value" -o tsv
```

## Step 3: GitHub Repository Setup

### 3.1 Create GitHub Secrets

Go to your repository → Settings → Secrets and variables → Actions, and add:

| Secret Name | Description | Example |
|-------------|-------------|---------|
| `AZURE_CREDENTIALS` | Azure service principal credentials | See below |
| `AZURE_CONTAINER_REGISTRY` | Container registry name | `acr1234567890` |
| `AZURE_RESOURCE_GROUP` | Resource group name | `rg-wordpress-prod` |
| `CONTAINER_APP_NAME` | Container app name | `wordpress-prod` |

### 3.2 Create Azure Service Principal

```bash
# Create service principal
az ad sp create-for-rbac \
  --name "github-actions-wordpress" \
  --role contributor \
  --scopes /subscriptions/{subscription-id}/resourceGroups/rg-wordpress-prod \
  --sdk-auth
```

Copy the JSON output and add it as `AZURE_CREDENTIALS` secret.

### 3.3 Upload Code to GitHub

```bash
# Initialize git repository
git init
git add .
git commit -m "Initial WordPress deployment setup"

# Add remote repository
git remote add origin https://github.com/yourusername/your-repo.git
git push -u origin main
```

## Step 4: Initial Deployment

### 4.1 Trigger Deployment

The GitHub Actions workflow will automatically trigger on push to main branch. You can also trigger manually:

1. Go to Actions tab in your GitHub repository
2. Select "Deploy WordPress to Azure Container Apps"
3. Click "Run workflow"
4. Choose environment and click "Run workflow"

### 4.2 Monitor Deployment

1. Check the Actions tab for deployment progress
2. Verify resources in Azure Portal
3. Test the WordPress site URL

## Step 5: WordPress Configuration

### 5.1 Access WordPress Admin

1. Navigate to your Container App URL
2. Complete WordPress setup wizard
3. Configure your site settings

### 5.2 Install Essential Plugins

```bash
# Connect to container and install plugins
az containerapp exec \
  --name wordpress-prod \
  --resource-group rg-wordpress-prod \
  --command "wp plugin install redis-cache --activate --allow-root --path=/var/www/html"
```

### 5.3 Configure Redis Caching

```bash
# Enable Redis object cache
az containerapp exec \
  --name wordpress-prod \
  --resource-group rg-wordpress-prod \
  --command "wp redis enable --allow-root --path=/var/www/html"
```

## Step 6: Automated Updates Configuration

### 6.1 Scheduled Updates

The system is configured to automatically update WordPress every Sunday at 2 AM UTC. You can modify the schedule in `.github/workflows/update-wordpress.yml`.

### 6.2 Manual Updates

To trigger manual updates:

1. Go to Actions tab
2. Select "Update WordPress Core and Plugins"
3. Click "Run workflow"
4. Choose update options and run

### 6.3 Update Monitoring

- Check update logs in GitHub Actions
- Monitor Application Insights for performance
- Review container logs for any issues

## Step 7: Custom Domain Setup (Optional)

### 7.1 Add Custom Domain

```bash
# Add custom domain to Container App
az containerapp hostname add \
  --hostname yourdomain.com \
  --name wordpress-prod \
  --resource-group rg-wordpress-prod
```

### 7.2 SSL Certificate

```bash
# Add SSL certificate
az containerapp hostname add \
  --hostname yourdomain.com \
  --name wordpress-prod \
  --resource-group rg-wordpress-prod \
  --certificate your-certificate-thumbprint
```

## Step 8: Monitoring and Maintenance

### 8.1 Application Insights

- Monitor performance metrics
- Set up alerts for critical issues
- Track user behavior and site health

### 8.2 Log Analytics

- Review container logs
- Monitor database performance
- Track security events

### 8.3 Backup Strategy

```bash
# Create database backup
az mysql flexible-server backup create \
  --resource-group rg-wordpress-prod \
  --name mysql-wordpress-prod \
  --backup-name "backup-$(date +%Y%m%d-%H%M%S)"
```

## Troubleshooting

### Common Issues

1. **Container fails to start**
   - Check container logs in Azure Portal
   - Verify environment variables
   - Check database connectivity

2. **Database connection issues**
   - Verify MySQL server is running
   - Check firewall rules
   - Validate connection string

3. **Update failures**
   - Check wp-cli installation
   - Verify file permissions
   - Review update logs

### Useful Commands

```bash
# Check container status
az containerapp show \
  --name wordpress-prod \
  --resource-group rg-wordpress-prod

# View container logs
az containerapp logs show \
  --name wordpress-prod \
  --resource-group rg-wordpress-prod

# Execute commands in container
az containerapp exec \
  --name wordpress-prod \
  --resource-group rg-wordpress-prod \
  --command "wp --info --allow-root --path=/var/www/html"
```

## Cost Optimization

### Container Apps Pricing
- **Consumption Plan**: Pay per vCPU and memory usage
- **Dedicated Plan**: Fixed pricing for consistent workloads

### Database Optimization
- Use Burstable tier for development
- Scale up for production workloads
- Enable auto-scaling for traffic spikes

### Storage Optimization
- Use Standard LRS for cost efficiency
- Implement lifecycle policies for old files
- Monitor storage usage regularly

## Security Best Practices

1. **Regular Updates**: Automated via GitHub Actions
2. **Secure Secrets**: Stored in Azure Key Vault
3. **Network Security**: Private endpoints where possible
4. **Access Control**: RBAC for all resources
5. **Monitoring**: Application Insights and Log Analytics

## Support and Maintenance

- Monitor GitHub Actions for update status
- Review Azure Advisor recommendations
- Keep Bicep templates updated
- Regular security audits

For additional support, refer to:
- [Azure Container Apps Documentation](https://docs.microsoft.com/en-us/azure/container-apps/)
- [WordPress Documentation](https://wordpress.org/support/)
- [GitHub Actions Documentation](https://docs.github.com/en/actions)
