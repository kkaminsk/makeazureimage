# Windows 365 Custom Image Automation

Automated deployment solution for Windows 365 custom images using Azure VM Image Builder.

## 🚀 Quick Start

### One-Command Deployment

```powershell
.\Deploy-W365CustomImage.ps1
```

This single command:
- ✅ Installs required Azure PowerShell modules
- ✅ Authenticates to Azure
- ✅ Creates resource group and networking
- ✅ Deploys managed identity with proper permissions
- ✅ Creates Azure Compute Gallery and image definition
- ✅ Deploys Azure VM Image Builder template
- ✅ Logs everything to Documents folder

### With Custom Parameters

```powershell
.\Deploy-W365CustomImage.ps1 `
    -Location "westus2" `
    -ResourceGroupName "rg-custom-w365" `
    -SubscriptionId "your-subscription-id"
```

## 📋 Prerequisites

- Azure subscription with permissions to create resources
- PowerShell 5.1 or later
- Internet connectivity
- Permissions to register resource providers (including Microsoft.ContainerInstance, Microsoft.KeyVault)

**That's it!** The script handles all Azure module installations and resource provider registrations automatically.

## 📦 What Gets Deployed

| Resource | Purpose |
|----------|---------|
| **Resource Group** | Container for all resources |
| **Virtual Network** | Isolated network for build VMs (10.100.0.0/16) |
| **Network Security Group** | Security rules for Image Builder |
| **Managed Identity** | Service principal with Contributor role |
| **Compute Gallery** | Repository for custom images |
| **Image Definition** | Win11-W365-Custom (Gen2, TrustedLaunch) |
| **Image Builder Template** | Build specification with customizations |

## 🔨 Build Process

After deployment completes, start the image build:

```powershell
# Verify Microsoft.ContainerInstance provider is registered (done automatically)
Get-AzResourceProvider -ProviderNamespace Microsoft.ContainerInstance | Select-Object RegistrationState

# Start the build
Start-AzImageBuilderTemplate `
    -ResourceGroupName 'rg-w365-customimage' `
    -Name 'w365-custom-image-template'
```

**Build Time**: 30-90 minutes

**Note**: If you see an error about Microsoft.ContainerInstance, wait 1-2 minutes for the provider registration to complete.

**Monitor Progress**: Azure Portal → Resource Groups → `IT_rg-w365-customimage_w365-custom-image-template`

## 📝 Logging

All operations are logged to:
```
%USERPROFILE%\Documents\W365Customimage-YYYY-MM-DD-HH-MM.log
```

Log includes:
- Detailed step-by-step progress
- Resource IDs and names
- Error messages with stack traces
- Next steps and commands

## 🎨 Customizations Included

### Base Image
- Windows 11 23H2 Enterprise
- Microsoft 365 Apps pre-installed
- AVD-optimized

### Applications Installed
- Visual Studio Code
- 7-Zip
- Google Chrome
- Adobe Acrobat Reader

### Windows Configuration
- Timezone: Eastern Standard Time
- Show file extensions in Explorer
- Show hidden files
- Disable Windows tips and suggestions
- Install all Windows Updates (excluding previews)

### Optimizations
- Disabled telemetry services
- Configured power settings for virtual environment
- Cleaned temporary files and event logs

## 🛠️ Customization Guide

### Add/Remove Applications

Edit `w365-image-template.json`, find the `InstallCoreApplications` section:

```json
"inline": [
    "winget install --id=Microsoft.PowerBI -e --silent --accept-package-agreements",
    "winget install --id=Zoom.Zoom -e --silent --accept-package-agreements"
]
```

Find application IDs at: https://winget.run

### Change Base Image

Edit `w365-image-template.json` source section:

```json
"source": {
    "publisher": "MicrosoftWindowsDesktop",
    "offer": "windows-10",
    "sku": "win10-22h2-ent",
    "version": "latest"
}
```

### Add Custom Scripts

Add new PowerShell customization blocks in `w365-image-template.json`:

```json
{
    "type": "PowerShell",
    "name": "InstallCustomApp",
    "inline": [
        "Write-Host 'Installing custom application...'",
        "# Your PowerShell commands here"
    ]
}
```

### Modify Network Settings

Edit `customimage.bicep` to change VNet address space:

```bicep
addressSpace: {
    addressPrefixes: [
        '10.200.0.0/16'  // Change this
    ]
}
```

## 📋 File Structure

```
CustomImage/
├── Deploy-W365CustomImage.ps1      # Main orchestration script
├── customimage.bicep                # Infrastructure template
├── w365-image-template.json         # Image Builder configuration
├── SPECIFICATION.md                 # Detailed technical specification
├── CustomImageGuide.md              # Original guide documentation
└── README.md                        # This file
```

## 🔐 Security & Permissions

### Managed Identity
- **Role**: Contributor (scoped to resource group only)
- **Purpose**: Create build resources and save images
- **Lifetime**: Persists after deployment for future builds

### Required User Permissions
- Subscription Contributor (or Resource Group Owner)
- User Access Administrator (for role assignments)
- Resource provider registration rights (automatically registers: Microsoft.VirtualMachineImages, Microsoft.Compute, Microsoft.Storage, Microsoft.Network, Microsoft.ManagedIdentity, Microsoft.ContainerInstance, Microsoft.KeyVault)

## 💰 Cost Estimate

**Per Image Build**:
- Build VM (Standard_D4s_v3, 4 vCPUs, 16 GB RAM): ~$0.30-0.50
- Temporary storage: ~$0.01
- Network: ~$0.01

**Ongoing Monthly**:
- Image storage: ~$0.10-0.20

**Total per build**: Less than $1.00

**Note**: VM size can be changed in `w365-image-template.json` if needed. Standard_D4s_v3 is used for broad quota availability.

## 🎯 Using the Custom Image

### In Windows 365

1. Open **Microsoft Intune admin center**
2. Navigate to **Windows 365** → **Provisioning Policies**
3. Create new policy
4. Select **Image type**: Gallery image
5. Choose: **Win11-W365-Custom**
6. Complete configuration and assign to users

### In Azure Virtual Desktop

1. Create new host pool
2. Select **Virtual machine images** → **See all images**
3. Choose **My items** → **Shared images**
4. Select: **Win11-W365-Custom**

## 🔄 Update Process

### Rebuild with Latest Updates

```powershell
# Rebuild creates new version automatically
Start-AzImageBuilderTemplate `
    -ResourceGroupName 'rg-w365-customimage' `
    -Name 'w365-custom-image-template'
```

New version will include:
- Latest Windows Updates
- Updated applications
- Any template changes you made

### Change Replication Regions

Edit `w365-image-template.json` distribute section:

```json
"replicationRegions": [
    "eastus",
    "westus2",
    "northeurope"
]
```

Redeploy the template and rebuild.

## 🐛 Troubleshooting

### Deployment Fails Immediately
- **Cause**: Role assignment not propagated
- **Fix**: Wait 60 seconds and try again

### Winget Commands Fail
- **Cause**: Wrong base image
- **Fix**: Ensure using Windows 11 AVD with M365 image

### Build Times Out
- **Cause**: Too many customizations or large downloads
- **Fix**: Increase `buildTimeoutInMinutes` in template

### Can't Find Image in Windows 365
- **Cause**: Image not in same region as network connection
- **Fix**: Add region to `replicationRegions` and rebuild

### Check Logs

```powershell
# View deployment log
Get-Content "$env:USERPROFILE\Documents\W365Customimage-*.log" | Select-Object -Last 50

# Check Image Builder status
Get-AzImageBuilderTemplate -ResourceGroupName 'rg-w365-customimage' -Name 'w365-custom-image-template'
```

## 📚 Additional Resources

- [Azure VM Image Builder Documentation](https://learn.microsoft.com/azure/virtual-machines/image-builder-overview)
- [Windows 365 Custom Images](https://learn.microsoft.com/windows-365/enterprise/custom-image)
- [Winget Package Repository](https://winget.run)
- [Azure Image Builder Supported Regions](https://learn.microsoft.com/azure/virtual-machines/image-builder-overview#regions)

## 🤝 Contributing

To add features or fix issues:
1. Test changes in non-production subscription
2. Update SPECIFICATION.md with changes
3. Update version history in SPECIFICATION.md
4. Submit changes with detailed description

## 📄 License

Use freely for Windows 365 and Azure Virtual Desktop deployments.

## ⚡ Quick Reference

```powershell
# Deploy everything
.\Deploy-W365CustomImage.ps1

# Start image build
Start-AzImageBuilderTemplate -ResourceGroupName 'rg-w365-customimage' -Name 'w365-custom-image-template'

# Check build status
Get-AzImageBuilderTemplate -ResourceGroupName 'rg-w365-customimage' -Name 'w365-custom-image-template' | Select-Object Name, LastRunStatus, ProvisioningState

# List image versions
Get-AzGalleryImageVersion -ResourceGroupName 'rg-w365-customimage' -GalleryName 'w365gallery' -GalleryImageDefinitionName 'Win11-W365-Custom'

# View recent log
Get-Content "$env:USERPROFILE\Documents\W365Customimage-*.log" | Select-Object -Last 50

# Delete everything (cleanup)
Remove-AzResourceGroup -Name 'rg-w365-customimage' -Force
```

---

**Ready to deploy?** Just run `.\Deploy-W365CustomImage.ps1` and follow the prompts! 🚀
