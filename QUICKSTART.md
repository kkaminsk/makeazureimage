# 🚀 Quick Start Guide - Windows 365 Custom Image

## What Was Built

A complete automated solution for creating Windows 365 custom images with **just ONE script**.

## Files Created

| File | Purpose | Size |
|------|---------|------|
| **Deploy-W365CustomImage.ps1** | Main script - runs everything | 11 KB |
| **customimage.bicep** | Infrastructure definition | 5 KB |
| **w365-image-template.json** | Image customization | 11 KB |
| **SPECIFICATION.md** | Technical details | 7 KB |
| **README.md** | Full documentation | 8 KB |
| **QUICKSTART.md** | This guide | 2 KB |

## Deployment Steps

### Step 1: Open PowerShell
Right-click PowerShell → **Run as Administrator** (recommended)

### Step 2: Navigate to Folder
```powershell
cd "C:\Users\KevinKaminski\OneDrive - Big Hat Group Inc\Documents\GitHub\TechmentorOrlando-2025-Windows365\CustomImage"
```

### Step 3: Run Deployment
```powershell
.\Deploy-W365CustomImage.ps1
```

**That's it!** The script will:
- ✅ Install required Azure modules
- ✅ Connect to Azure
- ✅ Register resource providers (including Microsoft.ContainerInstance, Microsoft.KeyVault)
- ✅ Create resource group
- ✅ Deploy networking (VNet, NSG)
- ✅ Create managed identity with permissions
- ✅ Create Azure Compute Gallery
- ✅ Deploy Image Builder template
- ✅ Log everything to Documents folder

### Step 4: Start Image Build

After deployment completes, the script will show you this command:

```powershell
# Verify provider is registered (done automatically by script)
Get-AzResourceProvider -ProviderNamespace Microsoft.ContainerInstance | Select-Object RegistrationState

# Start the build
Start-AzImageBuilderTemplate `
    -ResourceGroupName 'rg-w365-customimage' `
    -Name 'w365-custom-image-template'
```

Copy and run it to start building your custom image.

**Build time**: 30-90 minutes (uses Standard_D4s_v3 VM with 4 vCPUs)

**Note**: If Microsoft.ContainerInstance provider registration is still in progress, wait 1-2 minutes before starting the build.

### Step 5: Monitor Progress

Watch the build in Azure Portal:
- Look for staging resource group starting with `IT_rg-w365-customimage_`
- Check template status for completion

### Step 6: Use in Windows 365

Once build completes:
1. Go to **Microsoft Intune admin center**
2. **Windows 365** → **Provisioning Policies** → **Create policy**
3. Select **Gallery image** → **Win11-W365-Custom**
4. Complete and assign to users

## What's in the Custom Image

### Pre-installed Applications
- ✅ Visual Studio Code
- ✅ 7-Zip
- ✅ Google Chrome
- ✅ Adobe Acrobat Reader
- ✅ Microsoft 365 Apps (from base image)

### Windows Configuration
- ✅ Eastern timezone
- ✅ Show file extensions
- ✅ Show hidden files
- ✅ Disabled Windows tips
- ✅ All Windows Updates installed

### Optimizations
- ✅ Disabled telemetry
- ✅ Optimized power settings
- ✅ Cleaned temp files
- ✅ AVD-optimized base image

## Log File Location

Check your deployment log at:
```
C:\Users\KevinKaminski\Documents\W365Customimage-YYYY-MM-DD-HH-MM.log
```

## Custom Parameters

Deploy to different region or resource group:

```powershell
.\Deploy-W365CustomImage.ps1 `
    -Location "westus2" `
    -ResourceGroupName "rg-my-custom-images"
```

## Need to Customize?

### Add More Applications
Edit `w365-image-template.json` → Find `InstallCoreApplications` section → Add winget commands

### Change Settings
Edit `w365-image-template.json` → Find `ConfigureWindowsSettings` section → Add PowerShell commands

### Different Base Image
Edit `w365-image-template.json` → Find `source` section → Change publisher/offer/sku

See **README.md** for detailed customization examples.

## Troubleshooting

### "Module not found"
The script auto-installs modules. If it fails, install manually:
```powershell
Install-Module Az -Repository PSGallery -Force
```

### "Insufficient permissions"
You need Contributor + User Access Administrator on the subscription, plus permission to register resource providers

### "Microsoft.ContainerInstance not registered"
Wait 1-2 minutes for the provider to finish registering, or manually register:
```powershell
Register-AzResourceProvider -ProviderNamespace Microsoft.ContainerInstance
```

### "Deployment failed"
Check the log file in Documents folder for detailed error messages

### Build takes too long
Normal build time is 30-90 minutes. Check Azure Portal for status.

### Can't find image in Windows 365
- Ensure build completed successfully
- Check image is in same region as your network connection
- Add region to replication and rebuild if needed

## Quick Commands

```powershell
# Check deployment status
Get-AzResourceGroup -Name 'rg-w365-customimage'

# Check image builder status
Get-AzImageBuilderTemplate `
    -ResourceGroupName 'rg-w365-customimage' `
    -Name 'w365-custom-image-template'

# List image versions
Get-AzGalleryImageVersion `
    -ResourceGroupName 'rg-w365-customimage' `
    -GalleryName 'w365gallery' `
    -GalleryImageDefinitionName 'Win11-W365-Custom'

# View log
notepad "$env:USERPROFILE\Documents\W365Customimage-$(Get-Date -Format 'yyyy-MM-dd')*.log"

# Clean up everything
Remove-AzResourceGroup -Name 'rg-w365-customimage' -Force
```

## Cost

**Per build**: ~$0.50-1.00
- Build VM: Standard_D4s_v3 (4 vCPUs, 16 GB RAM)
- Build time: 30-90 minutes

**Monthly storage**: ~$0.10-0.20

Very affordable for custom image management!

**Note**: VM size can be adjusted in `w365-image-template.json` if you have quota for other VM families.

## Next Steps After Deployment

1. ✅ Run the deployment script
2. ✅ Start the image build
3. ✅ Wait 30-90 minutes
4. ✅ Create Windows 365 provisioning policy
5. ✅ Assign to users
6. ✅ Users get custom Cloud PCs!

## Support

- **Technical Details**: See SPECIFICATION.md
- **Full Documentation**: See README.md
- **Original Guide**: See CustomImageGuide.md

---

**Ready?** Just run `.\Deploy-W365CustomImage.ps1` and you're on your way! 🎉
