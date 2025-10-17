# Windows 365 Custom Image Automation - Application Specification

## Overview
Single-script solution for automated deployment of Windows 365 custom image infrastructure using Azure VM Image Builder.

## Solution Components

### 1. Deploy-W365CustomImage.ps1
**Purpose**: Main orchestration script with comprehensive logging

**Features**:
- Automated Azure module installation and validation
- Azure authentication with subscription context management
- Resource provider registration
- Infrastructure deployment via Bicep
- Image Builder template deployment
- Comprehensive logging to `Documents\W365Customimage-YYYY-MM-DD-HH-MM.log`

**Parameters**:
- `Location` - Azure region (default: eastus)
- `ResourceGroupName` - Resource group name (default: rg-w365-customimage)
- `SubscriptionId` - Optional subscription ID

### 2. customimage.bicep
**Purpose**: Infrastructure as Code defining all Azure resources

**Resources Deployed**:
- **Virtual Network**: 10.100.0.0/16 with imagebuilder subnet
- **Network Security Group**: Allows Azure Image Builder and internet access
- **User-Assigned Managed Identity**: For Image Builder permissions
- **Role Assignment**: Contributor role on resource group
- **Azure Compute Gallery**: Image repository
- **Image Definition**: Win11-W365-Custom (Gen2, TrustedLaunch)

**Outputs**: All resource IDs for template consumption

### 3. w365-image-template.json
**Purpose**: Azure VM Image Builder template

**Source Image**: Windows 11 23H2 AVD with Microsoft 365 Apps

**Customizations**:
1. **OS Optimization**: Disable telemetry, configure power settings
2. **Application Installation** (via winget):
   - Visual Studio Code
   - 7-Zip
   - Google Chrome
   - Adobe Acrobat Reader
3. **Windows Settings**: Timezone, Explorer options, disable tips
4. **Windows Updates**: Install all non-preview updates
5. **Cleanup**: Remove temp files, clear event logs

**Build Configuration**:
- VM Size: Standard_D4s_v3 (4 vCPUs, 16 GB RAM)
- OS Disk: 128 GB
- Timeout: 120 minutes
- Replication: Single region (deployment location)
- Note: VM size chosen for broad quota availability across regions

## Deployment Flow

```
1. Check/Install Azure PowerShell modules
   ├─ Az.Accounts, Az.Resources, Az.ManagedServiceIdentity
   ├─ Az.Compute, Az.Network, Az.ImageBuilder
   
2. Connect to Azure & verify subscription context

3. Register Azure Resource Providers
   ├─ Microsoft.VirtualMachineImages
   ├─ Microsoft.Compute, Microsoft.Storage
   ├─ Microsoft.Network, Microsoft.ManagedIdentity
   ├─ Microsoft.ContainerInstance (required for build VMs)

4. Deploy Infrastructure (Bicep)
   ├─ Create Resource Group
   ├─ Deploy VNet, NSG, Subnet
   ├─ Create Managed Identity
   ├─ Assign Contributor role
   ├─ Create Compute Gallery & Image Definition

5. Wait for role propagation (30 seconds)

6. Deploy Image Builder Template
   └─ Configure with deployed resource IDs

7. Output next steps and deployment details
```

## Security & Permissions

### Managed Identity Permissions
- **Role**: Contributor on resource group
- **Purpose**: Create build VMs, storage, and save images to gallery
- **Scope**: Limited to deployment resource group

### Required Azure Permissions (User)
- Resource group creation
- Resource deployment (Owner or Contributor + User Access Administrator)
- Resource provider registration (including Microsoft.ContainerInstance)

## Logging System

**Log Location**: `%USERPROFILE%\Documents\W365Customimage-YYYY-MM-DD-HH-MM.log`

**Log Levels**:
- **Info** (Cyan): Standard operations
- **Warning** (Yellow): Non-critical issues
- **Error** (Red): Failures
- **Success** (Green): Completed operations

**Log Content**:
- All deployment steps with timestamps
- Azure context information
- Resource deployment outputs
- Error details with stack traces

## Post-Deployment Steps

### Start Image Build
```powershell
# Ensure Microsoft.ContainerInstance provider is registered (done automatically by script)
# If running build command manually, verify registration:
Get-AzResourceProvider -ProviderNamespace Microsoft.ContainerInstance | Select-Object RegistrationState

Start-AzImageBuilderTemplate `
    -ResourceGroupName 'rg-w365-customimage' `
    -Name 'w365-custom-image-template'
```

### Monitor Build Progress
- **Portal**: Look for staging resource group `IT_<ResourceGroup>_<TemplateName>`
- **Duration**: 30-90 minutes depending on customizations
- **Status**: Check template status in Azure Portal

### Use Custom Image in Windows 365
1. Navigate to Microsoft Intune admin center
2. Go to **Windows 365** > **Provisioning Policies**
3. Create policy > Select **Gallery image**
4. Choose custom image: **Win11-W365-Custom**
5. Complete configuration and assign to users

## Customization Options

### Modify Applications
Edit `w365-image-template.json` customize section:
```json
"inline": [
    "winget install --id=<AppID> -e --silent --accept-package-agreements"
]
```

### Change Base Image
Update source section in `w365-image-template.json`:
```json
"source": {
    "publisher": "MicrosoftWindowsDesktop",
    "offer": "windows-11",
    "sku": "win11-23h2-avd-m365",
    "version": "latest"
}
```

### Adjust Network Configuration
Modify `customimage.bicep` addressSpace and addressPrefix values

### Add Replication Regions
Edit distribute section in `w365-image-template.json`:
```json
"replicationRegions": ["eastus", "westus2", "northeurope"]
```

## Error Handling

The script includes comprehensive error handling:
- Module installation failures
- Authentication issues
- Resource provider registration errors
- Deployment failures with detailed logging
- Automatic rollback via Azure Resource Manager

## Prerequisites

### Azure Subscription Requirements
- Active Azure subscription
- Sufficient quota for:
  - Standard_D4s_v3 VM (4 vCPUs, DSv3 family)
  - Standard storage account
  - Public IP address
- Note: Standard_D4s_v3 is used for broad quota availability. Can be changed to other D-series VMs if needed

### Local Requirements
- Windows operating system
- PowerShell 5.1 or PowerShell 7+
- Internet connectivity
- Administrator rights (recommended)

### Azure Image Builder Supported Regions
eastus, eastus2, westus, westus2, westus3, northcentralus, southcentralus,  
westcentralus, centralus, northeurope, westeurope, uksouth, ukwest,  
francecentral, canadacentral, canadaeast, australiaeast, australiasoutheast,  
southeastasia, japaneast, koreacentral, brazilsouth, southafricanorth

## Maintenance & Updates

### Update Base Image
Re-run the Image Builder template build to pull latest Windows updates

### Add New Applications
1. Edit `w365-image-template.json` customize section
2. Redeploy Image Builder template
3. Start new build

### Version Management
Each build creates a new version in the Compute Gallery with automatic versioning

## Cost Considerations

**One-Time Costs per Build**:
- Build VM (Standard_D4s_v3): ~$0.15-0.50 per hour (1-2 hours typical)
- Temporary storage: ~$0.01
- Public IP: ~$0.01

**Ongoing Costs**:
- Storage for images in gallery: ~$0.05/GB/month
- Network egress if replicating to multiple regions

**Estimated Total**: $0.50-1.00 per image build

## Support & Troubleshooting

### Common Issues
1. **Role assignment propagation**: Wait 60 seconds if deployment fails immediately
2. **Winget failures**: Verify Windows 11 AVD base image is used
3. **Network timeouts**: Check NSG rules and internet connectivity
4. **Build failures**: Review staging resource group logs in Portal

### Logs Location
- **Deployment log**: Documents folder
- **Build logs**: Azure Portal > Image Builder Template > Run output

### Contact
Refer to repository README for support channels

## Version History
- **v1.0** (2025-10-14): Initial release with complete automation
