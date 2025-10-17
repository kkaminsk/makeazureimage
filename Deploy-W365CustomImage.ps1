<#
.SYNOPSIS
    Deploys Windows 365 Custom Image infrastructure with Azure VM Image Builder

.DESCRIPTION
    This script automates the complete deployment of:
    - Resource Group
    - Virtual Network and Subnet
    - User-Assigned Managed Identity with proper role assignments
    - Azure Compute Gallery and Image Definition
    - Azure VM Image Builder template
    
    All operations are logged to Documents folder as W365Customimage-YYYY-MM-DD-HH-MM.log
    
    The script will interactively prompt for:
    - Azure Subscription
    - Azure Region (default: westus3)
    - Resource Group Name (default: rg-w365-customimage)

.EXAMPLE
    .\Deploy-W365CustomImage.ps1
#>

[CmdletBinding()]
param()


# Set strict error handling
$ErrorActionPreference = "Stop"
Set-StrictMode -Version Latest

# Initialize logging
$timestamp = Get-Date -Format "yyyy-MM-dd-HH-mm"
$logPath = Join-Path -Path ([Environment]::GetFolderPath("MyDocuments")) -ChildPath "W365Customimage-$timestamp.log"

function Write-Log {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Message,
        
        [Parameter(Mandatory = $false)]
        [ValidateSet('Info', 'Warning', 'Error', 'Success')]
        [string]$Level = 'Info'
    )
    
    $timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
    $logMessage = "[$timestamp] [$Level] $Message"
    
    # Write to console with color
    switch ($Level) {
        'Info'    { Write-Host $logMessage -ForegroundColor Cyan }
        'Warning' { Write-Host $logMessage -ForegroundColor Yellow }
        'Error'   { Write-Host $logMessage -ForegroundColor Red }
        'Success' { Write-Host $logMessage -ForegroundColor Green }
    }
    
    # Write to log file
    Add-Content -Path $logPath -Value $logMessage
}

function Select-AzureSubscription {
    Write-Host "`n=== Azure Subscription Selection ===" -ForegroundColor Cyan
    
    $subscriptions = Get-AzSubscription | Sort-Object Name
    
    if ($subscriptions.Count -eq 0) {
        throw "No Azure subscriptions found. Please check your account permissions."
    }
    
    if ($subscriptions.Count -eq 1) {
        Write-Host "Only one subscription available: $($subscriptions[0].Name)" -ForegroundColor Green
        return $subscriptions[0]
    }
    
    Write-Host "`nAvailable subscriptions:" -ForegroundColor White
    for ($i = 0; $i -lt $subscriptions.Count; $i++) {
        Write-Host "  [$($i + 1)] $($subscriptions[$i].Name) ($($subscriptions[$i].Id))" -ForegroundColor Gray
    }
    
    do {
        $selection = Read-Host "`nSelect subscription number [1-$($subscriptions.Count)]"
        $index = $selection -as [int]
    } while ($index -lt 1 -or $index -gt $subscriptions.Count)
    
    return $subscriptions[$index - 1]
}

function Select-AzureLocation {
    param(
        [string]$DefaultLocation = "westus3"
    )
    
    Write-Host "`n=== Azure Location Selection ===" -ForegroundColor Cyan
    
    # Image Builder supported regions
    $supportedLocations = @(
        "westus3", "eastus", "eastus2", "westus", "westus2",
        "northcentralus", "southcentralus", "westcentralus", "centralus",
        "northeurope", "westeurope", "uksouth", "ukwest",
        "francecentral", "canadacentral", "canadaeast",
        "australiaeast", "australiasoutheast",
        "southeastasia", "japaneast", "koreacentral",
        "brazilsouth", "southafricanorth"
    ) | Sort-Object
    
    Write-Host "`nSupported Azure Image Builder regions:" -ForegroundColor White
    $columns = 3
    for ($i = 0; $i -lt $supportedLocations.Count; $i += $columns) {
        $line = ""
        for ($j = 0; $j -lt $columns -and ($i + $j) -lt $supportedLocations.Count; $j++) {
            $index = $i + $j
            $line += "  [$($index + 1)] $($supportedLocations[$index])".PadRight(30)
        }
        Write-Host $line -ForegroundColor Gray
    }
    
    Write-Host ""
    $defaultIndex = [array]::IndexOf($supportedLocations, $DefaultLocation)
    if ($defaultIndex -ge 0) {
        Write-Host "Default: [$($defaultIndex + 1)] $DefaultLocation" -ForegroundColor Yellow
    }
    
    do {
        $selection = Read-Host "`nSelect location number [1-$($supportedLocations.Count)] or press Enter for default ($DefaultLocation)"
        
        if ([string]::IsNullOrWhiteSpace($selection)) {
            return $DefaultLocation
        }
        
        $index = $selection -as [int]
    } while ($index -lt 1 -or $index -gt $supportedLocations.Count)
    
    return $supportedLocations[$index - 1]
}

function Get-ResourceGroupName {
    param(
        [string]$DefaultName = "rg-w365-customimage"
    )
    
    Write-Host "`n=== Resource Group Name ===" -ForegroundColor Cyan
    Write-Host "Default: $DefaultName" -ForegroundColor Yellow
    
    $name = Read-Host "`nEnter resource group name or press Enter for default ($DefaultName)"
    
    if ([string]::IsNullOrWhiteSpace($name)) {
        return $DefaultName
    }
    
    return $name.Trim()
}

# Main deployment function
function Start-Deployment {
    try {
        Write-Log "=== Windows 365 Custom Image Infrastructure Deployment ===" -Level Info
        Write-Log "Log file: $logPath" -Level Info
        
        # Check if running as administrator (recommended)
        $currentPrincipal = New-Object Security.Principal.WindowsPrincipal([Security.Principal.WindowsIdentity]::GetCurrent())
        $isAdmin = $currentPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        if (-not $isAdmin) {
            Write-Log "Warning: Not running as administrator. Some operations may require elevation." -Level Warning
        }
        
        # Step 1: Check Azure PowerShell modules
        Write-Log "Step 1: Checking Azure PowerShell modules..." -Level Info
        $requiredModules = @('Az.Accounts', 'Az.Resources', 'Az.ManagedServiceIdentity', 'Az.Compute', 'Az.Network', 'Az.ImageBuilder')
        
        foreach ($module in $requiredModules) {
            if (-not (Get-Module -ListAvailable -Name $module)) {
                Write-Log "Installing module: $module" -Level Info
                Install-Module -Name $module -Repository PSGallery -Force -AllowClobber -Scope CurrentUser
            } else {
                Write-Log "Module already installed: $module" -Level Info
            }
        }
        
        # Import modules
        Import-Module Az.Accounts, Az.Resources, Az.ManagedServiceIdentity, Az.Compute, Az.Network, Az.ImageBuilder -Force
        Write-Log "All required modules loaded" -Level Success
        
        # Step 1.5: Check and install Bicep CLI
        Write-Log "Step 1.5: Checking Bicep CLI installation..." -Level Info
        
        try {
            $bicepVersion = bicep --version 2>$null
            if ($bicepVersion) {
                Write-Log "Bicep CLI already installed: $bicepVersion" -Level Info
            }
        }
        catch {
            Write-Log "Bicep CLI not found. Installing..." -Level Warning
            
            # Install Bicep CLI using winget or manual download
            try {
                # Try winget first (fastest method on Windows 11)
                $wingetCheck = Get-Command winget -ErrorAction SilentlyContinue
                if ($wingetCheck) {
                    Write-Log "Installing Bicep via winget..." -Level Info
                    winget install --id Microsoft.Bicep --silent --accept-package-agreements --accept-source-agreements 2>&1 | Out-Null
                    
                    # Refresh PATH
                    $env:Path = [System.Environment]::GetEnvironmentVariable("Path","Machine") + ";" + [System.Environment]::GetEnvironmentVariable("Path","User")
                }
                else {
                    # Manual installation method
                    Write-Log "Installing Bicep manually..." -Level Info
                    $installPath = "$env:USERPROFILE\.bicep"
                    New-Item -ItemType Directory -Path $installPath -Force | Out-Null
                    
                    $bicepUrl = "https://github.com/Azure/bicep/releases/latest/download/bicep-win-x64.exe"
                    $bicepExe = Join-Path -Path $installPath -ChildPath "bicep.exe"
                    
                    Invoke-WebRequest -Uri $bicepUrl -OutFile $bicepExe -UseBasicParsing
                    
                    # Add to PATH for current session
                    $env:Path += ";$installPath"
                    
                    # Add to user PATH permanently
                    $userPath = [Environment]::GetEnvironmentVariable("Path", "User")
                    if ($userPath -notlike "*$installPath*") {
                        [Environment]::SetEnvironmentVariable("Path", "$userPath;$installPath", "User")
                    }
                }
                
                # Verify installation
                $bicepVersion = bicep --version 2>$null
                if ($bicepVersion) {
                    Write-Log "Bicep CLI installed successfully: $bicepVersion" -Level Success
                }
                else {
                    throw "Bicep installation completed but command not found. Please restart PowerShell and try again."
                }
            }
            catch {
                Write-Log "Failed to install Bicep automatically: $($_.Exception.Message)" -Level Error
                Write-Log "Please install Bicep manually from: https://aka.ms/bicep-install" -Level Error
                throw "Bicep CLI installation failed. Please install manually and rerun the script."
            }
        }
        
        # Step 2: Connect to Azure and select subscription
        Write-Log "Step 2: Connecting to Azure..." -Level Info
        
        $azContext = Get-AzContext
        if (-not $azContext) {
            Write-Log "No Azure context found. Initiating login..." -Level Warning
            Connect-AzAccount
            $azContext = Get-AzContext
        }
        
        Write-Log "Connected to Azure as: $($azContext.Account.Id)" -Level Success
        
        # Interactive subscription selection
        $selectedSubscription = Select-AzureSubscription
        Set-AzContext -SubscriptionId $selectedSubscription.Id | Out-Null
        $azContext = Get-AzContext
        
        $currentSubscriptionId = $azContext.Subscription.Id
        $currentSubscriptionName = $azContext.Subscription.Name
        Write-Log "Selected subscription: $currentSubscriptionName" -Level Success
        Write-Log "  Subscription ID: $currentSubscriptionId" -Level Info
        Write-Log "  Tenant: $($azContext.Tenant.Id)" -Level Info
        
        # Interactive location selection
        $Location = Select-AzureLocation -DefaultLocation "westus3"
        Write-Log "Selected location: $Location" -Level Success
        
        # Interactive resource group name
        $ResourceGroupName = Get-ResourceGroupName -DefaultName "rg-w365-customimage"
        Write-Log "Resource group name: $ResourceGroupName" -Level Success
        
        # Step 3: Register required resource providers
        Write-Log "Step 3: Registering required Azure resource providers..." -Level Info
        
        $providers = @(
            'Microsoft.VirtualMachineImages',
            'Microsoft.Compute',
            'Microsoft.Storage',
            'Microsoft.Network',
            'Microsoft.ManagedIdentity',
            'Microsoft.ContainerInstance',
            'Microsoft.KeyVault'
        )
        
        foreach ($provider in $providers) {
            $registration = Get-AzResourceProvider -ProviderNamespace $provider
            if ($registration.RegistrationState -ne 'Registered') {
                Write-Log "Registering provider: $provider" -Level Info
                Register-AzResourceProvider -ProviderNamespace $provider | Out-Null
            } else {
                Write-Log "Provider already registered: $provider" -Level Info
            }
        }
        Write-Log "All resource providers registered" -Level Success
        
        # Step 4: Deploy infrastructure using Bicep
        Write-Log "Step 4: Deploying infrastructure with Bicep..." -Level Info
        
        $bicepFile = Join-Path -Path $PSScriptRoot -ChildPath "customimage.bicep"
        if (-not (Test-Path $bicepFile)) {
            throw "Bicep file not found: $bicepFile"
        }
        
        # Define deployment parameters
        $deploymentParams = @{
            location = $Location
        }
        
        Write-Log "Creating resource group: $ResourceGroupName in $Location" -Level Info
        $rg = New-AzResourceGroup -Name $ResourceGroupName -Location $Location -Force
        Write-Log "Resource group created/updated" -Level Success
        
        Write-Log "Validating Bicep template..." -Level Info
        
        # Pre-validate the template to get detailed errors
        $validation = Test-AzResourceGroupDeployment `
            -ResourceGroupName $ResourceGroupName `
            -TemplateFile $bicepFile `
            -TemplateParameterObject $deploymentParams
        
        if ($validation) {
            Write-Log "Template validation errors found:" -Level Error
            foreach ($validationError in $validation) {
                Write-Log "  Code: $($validationError.Code)" -Level Error
                Write-Log "  Message: $($validationError.Message)" -Level Error
                if ($validationError.Details) {
                    foreach ($detail in $validationError.Details) {
                        Write-Log "    Detail: $($detail.Code) - $($detail.Message)" -Level Error
                    }
                }
            }
            throw "Template validation failed. Please fix the errors above and try again."
        }
        
        Write-Log "Template validation passed" -Level Success
        Write-Log "Starting Bicep deployment..." -Level Info
        
        try {
            $deployment = New-AzResourceGroupDeployment `
                -ResourceGroupName $ResourceGroupName `
                -TemplateFile $bicepFile `
                -TemplateParameterObject $deploymentParams `
                -Name "w365-customimage-deployment-$timestamp" `
                -ErrorVariable deploymentErrors `
                -Verbose
            
            if ($deployment.ProvisioningState -eq 'Succeeded') {
                Write-Log "Infrastructure deployment completed successfully" -Level Success
            } else {
                throw "Deployment failed with state: $($deployment.ProvisioningState)"
            }
        }
        catch {
            Write-Log "Bicep deployment validation/execution failed" -Level Error
            Write-Log "Error: $($_.Exception.Message)" -Level Error
            
            # Try to extract detailed error information
            if ($_.Exception.Response) {
                Write-Log "Response Status: $($_.Exception.Response.StatusCode)" -Level Error
            }
            
            # Check for detailed error in the error record
            if ($_.ErrorDetails) {
                Write-Log "Error Details: $($_.ErrorDetails.Message)" -Level Error
            }
            
            # Parse Azure deployment errors if available
            $errorContent = $_.Exception.Message
            if ($errorContent -match 'tracking id is ''([^'']+)''') {
                $trackingId = $matches[1]
                Write-Log "Azure Tracking ID: $trackingId" -Level Error
                Write-Log "Use this tracking ID to investigate in Azure Portal: Activity Log" -Level Info
            }
            
            throw
        }
        
        # Extract outputs
        $managedIdentityId = $deployment.Outputs.managedIdentityId.Value
        $managedIdentityPrincipalId = $deployment.Outputs.managedIdentityPrincipalId.Value
        $galleryName = $deployment.Outputs.galleryName.Value
        $imageDefinitionId = $deployment.Outputs.imageDefinitionId.Value
        $vnetId = $deployment.Outputs.vnetId.Value
        $subnetId = $deployment.Outputs.subnetId.Value
        
        Write-Log "Deployment outputs:" -Level Info
        Write-Log "  Managed Identity ID: $managedIdentityId" -Level Info
        Write-Log "  Managed Identity Principal ID: $managedIdentityPrincipalId" -Level Info
        Write-Log "  Compute Gallery: $galleryName" -Level Info
        Write-Log "  Image Definition ID: $imageDefinitionId" -Level Info
        Write-Log "  VNet ID: $vnetId" -Level Info
        Write-Log "  Subnet ID: $subnetId" -Level Info
        
        # Step 5: Wait for role assignment propagation
        Write-Log "Step 5: Waiting for role assignment propagation (30 seconds)..." -Level Info
        Start-Sleep -Seconds 30
        Write-Log "Propagation wait complete" -Level Success
        
        # Step 6: Deploy Azure Image Builder template
        Write-Log "Step 6: Deploying Azure VM Image Builder template..." -Level Info
        
        $imageTemplateFile = Join-Path -Path $PSScriptRoot -ChildPath "w365-image-template.json"
        if (-not (Test-Path $imageTemplateFile)) {
            throw "Image template file not found: $imageTemplateFile"
        }
        
        # Update placeholder values in the template
        $imageTemplateName = "w365-custom-image-template"
        
        # Check if image template already exists and delete it
        $existingTemplate = Get-AzImageBuilderTemplate -ResourceGroupName $ResourceGroupName -Name $imageTemplateName -ErrorAction SilentlyContinue
        if ($existingTemplate) {
            Write-Log "Existing Image Builder template found. Deleting..." -Level Warning
            Remove-AzImageBuilderTemplate -ResourceGroupName $ResourceGroupName -Name $imageTemplateName
            Write-Log "Existing template deleted" -Level Success
            Start-Sleep -Seconds 5
        }
        
        # Create parameters for template deployment
        $imageTemplateParams = @{
            imageTemplateName = $imageTemplateName
            'api-version' = "2022-07-01"
            location = $Location
            managedIdentity = $managedIdentityId
            subscriptionID = $currentSubscriptionId
            galleryResourceGroup = $ResourceGroupName
            galleryName = $galleryName
            imageDefinitionName = "Win11-W365-Custom"
            subnetId = $subnetId
        }
        
        Write-Log "Deploying Image Builder template..." -Level Info
        $imageTemplateDeployment = New-AzResourceGroupDeployment `
            -ResourceGroupName $ResourceGroupName `
            -TemplateFile $imageTemplateFile `
            -TemplateParameterObject $imageTemplateParams `
            -Name "w365-imagetemplate-$timestamp" `
            -Verbose
        
        if ($imageTemplateDeployment.ProvisioningState -eq 'Succeeded') {
            Write-Log "Image Builder template deployed successfully" -Level Success
        } else {
            throw "Image Builder template deployment failed: $($imageTemplateDeployment.ProvisioningState)"
        }
        
        # Step 7: Display next steps
        Write-Log "=== DEPLOYMENT COMPLETED SUCCESSFULLY ===" -Level Success
        Write-Log "Next Steps:" -Level Info
        Write-Log "1. Review the deployed resources in the Azure Portal" -Level Info
        Write-Log "2. To start the image build, run:" -Level Info
        Write-Log "   Start-AzImageBuilderTemplate -ResourceGroupName '$ResourceGroupName' -Name '$imageTemplateName'" -Level Info
        Write-Log "3. Monitor the build progress in Azure Portal (30-90 minutes)" -Level Info
        Write-Log "4. Once complete, use the custom image in Windows 365 provisioning policies" -Level Info
        Write-Log "Resource Group: $ResourceGroupName" -Level Info
        Write-Log "Location: $Location" -Level Info
        Write-Log "Compute Gallery: $galleryName" -Level Info
        Write-Log "Image Template: $imageTemplateName" -Level Info
        Write-Log "Full log saved to: $logPath" -Level Success
        
    }
    catch {
        Write-Log "DEPLOYMENT FAILED: $($_.Exception.Message)" -Level Error
        Write-Log "Stack trace: $($_.ScriptStackTrace)" -Level Error
        Write-Log "Full log saved to: $logPath" -Level Error
        throw
    }
}

# Execute deployment
Start-Deployment
