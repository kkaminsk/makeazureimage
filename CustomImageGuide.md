Of course\! Creating a custom image for Windows 365 using Azure VM Image Builder (AIB) is a powerful way to ensure your Cloud PCs are provisioned with the exact applications, settings, and updates your organization needs from the start.

This guide will walk you through the process, from setting up the necessary resources to deploying a Cloud PC with your new custom image.

-----

### \#\# What is Azure VM Image Builder?

Azure VM Image Builder (AIB) is a fully managed Azure service that lets you automate the creation, patching, and distribution of custom VM images. You define the entire build process in a JSON template—what base image to use, what scripts to run, what updates to install, and where to save the final image. This makes the process repeatable, consistent, and easy to integrate into a DevOps pipeline. 🤖

-----

### \#\# Step 1: Set Up Prerequisites

Before you can build an image, you need a few key Azure resources in place. It's best to create them all in the **same resource group** for easy management.

#### **1. User-Assigned Managed Identity**

AIB needs permissions to create and manage resources during the build process (like temporary VMs, storage, etc.) and to save the final image to your gallery.

  * Create a **User-Assigned Managed Identity**.
  * Assign this identity the **Contributor** role on your resource group. This provides the necessary permissions for the build process.

#### **2. Azure Compute Gallery**

This is where your finished, versioned images will be stored.

  * Create an **Azure Compute Gallery**.
  * Inside the gallery, create an **Image Definition**. This is a logical grouping for different versions of the same image.
      * **OS:** Windows
      * **VM Generation:** Gen 2 (Required for Windows 11 and trusted launch)
      * **OS State:** Generalized
      * **Publisher, Offer, SKU:** Define your own custom values (e.g., Publisher: `Contoso`, Offer: `W365-Custom`, SKU: `Win11-Office-Dev`).

#### **3. Virtual Network (Optional but Recommended)**

If your image customization requires access to on-premises resources (like a domain controller or file shares for installing software), you must provide a VNet for the build VM. If not, AIB can use its own temporary network.

-----

### \#\# Step 2: Create the Image Builder JSON Template

The heart of the AIB process is the JSON template. This file tells AIB exactly how to build your image. Below is a commented example template. Save this as `w365-image-template.json`.

```json
{
    "$schema": "https://schema.management.azure.com/schemas/2019-04-01/deploymentTemplate.json#",
    "contentVersion": "1.0.0.0",
    "parameters": {
        "imageTemplateName": { "type": "string" },
        "api-version": { "type": "string" },
        "location": { "type": "string" },
        "managedIdentity": { "type": "string" }
    },
    "resources": [
        {
            "name": "[parameters('imageTemplateName')]",
            "type": "Microsoft.VirtualMachineImages/imageTemplates",
            "apiVersion": "[parameters('api-version')]",
            "location": "[parameters('location')]",
            "dependsOn": [],
            "tags": {
                "Purpose": "Windows 365 Custom Image"
            },
            "identity": {
                "type": "UserAssigned",
                "userAssignedIdentities": {
                    "[parameters('managedIdentity')]": {}
                }
            },
            "properties": {
                "vmProfile": {
                    "vmSize": "Standard_DS2_v2",
                    "osDiskSizeGB": 128
                    // "vnetConfig": {
                    //     "subnetId": "/subscriptions/<subscriptionID>/resourceGroups/<vnetRG>/providers/Microsoft.Network/virtualNetworks/<vnetName>/subnets/<subnetName>"
                    // }
                },

                "source": {
                    "type": "PlatformImage",
                    "publisher": "MicrosoftWindowsDesktop",
                    "offer": "windows-11",
                    "sku": "win11-23h2-avd-m365",
                    "version": "latest"
                },

                "customize": [
                    {
                        "type": "PowerShell",
                        "name": "InstallCoreApps",
                        "inline": [
                            "Write-Host 'Starting application installs...'",
                            "winget install --id=Microsoft.VisualStudioCode -e --accept-package-agreements",
                            "winget install --id=7zip.7zip -e --accept-package-agreements",
                            "Write-Host 'Application installs complete.'"
                        ]
                    },
                    {
                        "type": "WindowsUpdate",
                        "searchCriteria": "IsInstalled=0",
                        "filters": [
                            "exclude:$_.Title -like '*Preview*'",
                            "include:$true"
                        ],
                        "updateLimit": 40
                    },
                    {
                        "type": "WindowsRestart",
                        "restartCheckCommand": "echo $true",
                        "restartTimeout": "10m"
                    }
                ],

                "distribute": [
                    {
                        "type": "SharedImage",
                        "galleryImageId": "/subscriptions/<subscriptionID>/resourceGroups/<galleryRG>/providers/Microsoft.Compute/galleries/<galleryName>/images/<imageDefName>",
                        "runOutputName": "w365_custom_win11_image",
                        "artifactTags": {
                            "source": "AzureImageBuilder",
                            "baseos": "Windows11-23H2"
                        },
                        "replicationRegions": [
                            "eastus"
                        ]
                    }
                ]
            }
        }
    ]
}
```

**Key Sections Explained:**

  * **`identity`**: This is where you specify the Resource ID of the User-Assigned Managed Identity you created.
  * **`source`**: The base image to start from. The `windows-11-avd-m365` image is highly recommended as it comes pre-optimized for virtual environments and includes Microsoft 365 Apps.
  * **`customize`**: This array contains your build steps.
      * **PowerShell**: Run inline scripts or scripts from a URL (like GitHub) to install software, change registry keys, or perform other configurations. Here, we use **Winget** to install VS Code and 7-Zip.
      * **WindowsUpdate**: This customizer automatically installs the latest Windows Updates, ensuring your image is patched and secure.
      * **WindowsRestart**: Crucial for applying updates or software installs that require a reboot during the build process.
  * **`distribute`**: Defines the destination for the final image. You provide the full Resource ID of the **Image Definition** you created in your Azure Compute Gallery.

-----

### \#\# Step 3: Create and Run the Image Build

Now you'll use Azure PowerShell or Azure CLI to submit your template and kick off the build.

#### **Using Azure PowerShell**

```powershell
# 1. Set your variables
$subscriptionID = "your-subscription-id"
$resourceGroupName = "your-resource-group"
$location = "EastUS" # Must be a supported AIB region
$imageTemplateName = "w365CustomImageTemplate"
$identityName = "your-managed-identity-name"

# Get the managed identity resource ID
$identityId = (Get-AzUserAssignedIdentity -ResourceGroupName $resourceGroupName -Name $identityName).Id

# 2. Create the Template Resource in Azure
New-AzResourceGroupDeployment `
    -ResourceGroupName $resourceGroupName `
    -TemplateFile .\w365-image-template.json `
    -imageTemplateName $imageTemplateName `
    -api-version "2022-07-01" `
    -location $location `
    -managedIdentity $identityId

# 3. Start the Image Build
Start-AzImageBuilderTemplate -ResourceGroupName $resourceGroupName -Name $imageTemplateName -NoWait
```

The build process can take anywhere from **30 to 90 minutes**, depending on the complexity of your customizations and the number of Windows Updates. You can monitor its progress in the Azure portal by looking for a staging resource group that AIB creates, which will be named something like `IT_<YourResourceGroupName>_<TemplateName>`.

-----

### \#\# Step 4: Use the Custom Image in Windows 365

Once the build successfully completes, a new version of your image will appear in your Azure Compute Gallery.

1.  Navigate to the **Windows 365** section in the **Microsoft Intune admin center**.
2.  Go to **Provisioning Policies** and select **Create policy**.
3.  On the **General** tab, give your policy a name.
4.  On the **Image** tab:
      * **Image type**: Select **Gallery image**.
      * Click **Select** and choose your custom image from the list. It will appear with the name you defined in the Image Definition.
5.  Complete the rest of the policy configuration (network connection, assignments, etc.) as you normally would.
6.  Assign this policy to a user group. The next time a user in that group is licensed, their Cloud PC will be provisioned using your fully customized, up-to-date image. ✅