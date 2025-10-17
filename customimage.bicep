// Windows 365 Custom Image Infrastructure
// This Bicep template deploys all required resources for Azure VM Image Builder

@description('Azure region for all resources')
param location string = resourceGroup().location

@description('Prefix for resource naming')
param resourcePrefix string = 'w365'

@description('Tags to apply to all resources')
param tags object = {
  Purpose: 'Windows 365 Custom Image'
  Environment: 'Production'
  ManagedBy: 'Bicep'
}

// Variables
var managedIdentityName = '${resourcePrefix}-imagebuilder-identity'
var galleryName = replace('${resourcePrefix}gallery', '-', '')
var imageDefinitionName = 'Win11-W365-Custom'
var vnetName = '${resourcePrefix}-vnet'
var subnetName = 'imagebuilder-subnet'
var nsgName = '${resourcePrefix}-nsg'

// Network Security Group
resource nsg 'Microsoft.Network/networkSecurityGroups@2023-05-01' = {
  name: nsgName
  location: location
  tags: tags
  properties: {
    securityRules: [
      {
        name: 'AllowAzureCloudOutbound'
        properties: {
          description: 'Allow outbound to Azure Cloud services'
          protocol: '*'
          sourcePortRange: '*'
          destinationPortRange: '*'
          sourceAddressPrefix: '*'
          destinationAddressPrefix: 'AzureCloud'
          access: 'Allow'
          priority: 100
          direction: 'Outbound'
        }
      }
      {
        name: 'AllowInternetOutbound'
        properties: {
          description: 'Allow outbound internet for Windows Updates and downloads'
          protocol: '*'
          sourcePortRange: '*'
          destinationPortRange: '*'
          sourceAddressPrefix: '*'
          destinationAddressPrefix: 'Internet'
          access: 'Allow'
          priority: 110
          direction: 'Outbound'
        }
      }
    ]
  }
}

// Virtual Network
resource vnet 'Microsoft.Network/virtualNetworks@2023-05-01' = {
  name: vnetName
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        '10.100.0.0/16'
      ]
    }
    subnets: [
      {
        name: subnetName
        properties: {
          addressPrefix: '10.100.1.0/24'
          networkSecurityGroup: {
            id: nsg.id
          }
          privateEndpointNetworkPolicies: 'Disabled'
          privateLinkServiceNetworkPolicies: 'Disabled'
        }
      }
    ]
  }
}

// User-Assigned Managed Identity
resource managedIdentity 'Microsoft.ManagedIdentity/userAssignedIdentities@2023-01-31' = {
  name: managedIdentityName
  location: location
  tags: tags
}

// Role Assignment: Contributor on Resource Group
resource contributorRoleAssignment 'Microsoft.Authorization/roleAssignments@2022-04-01' = {
  name: guid(resourceGroup().id, managedIdentity.id, 'Contributor')
  scope: resourceGroup()
  properties: {
    roleDefinitionId: subscriptionResourceId('Microsoft.Authorization/roleDefinitions', 'b24988ac-6180-42a0-ab88-20f7382dd24c') // Contributor
    principalId: managedIdentity.properties.principalId
    principalType: 'ServicePrincipal'
  }
}

// Azure Compute Gallery
resource gallery 'Microsoft.Compute/galleries@2023-07-03' = {
  name: galleryName
  location: location
  tags: tags
  properties: {
    description: 'Windows 365 Custom Image Gallery'
  }
}

// Image Definition
resource imageDefinition 'Microsoft.Compute/galleries/images@2023-07-03' = {
  parent: gallery
  name: imageDefinitionName
  location: location
  tags: tags
  properties: {
    osType: 'Windows'
    osState: 'Generalized'
    hyperVGeneration: 'V2'
    identifier: {
      publisher: 'TechmentorOrlando'
      offer: 'W365-Custom'
      sku: 'Win11-23H2-M365'
    }
    recommended: {
      vCPUs: {
        min: 2
        max: 8
      }
      memory: {
        min: 4
        max: 32
      }
    }
    features: [
      {
        name: 'SecurityType'
        value: 'TrustedLaunchSupported'
      }
    ]
    architecture: 'x64'
    description: 'Windows 11 23H2 with Microsoft 365 Apps and custom configurations for Windows 365'
  }
}

// Outputs
output managedIdentityId string = managedIdentity.id
output managedIdentityPrincipalId string = managedIdentity.properties.principalId
output managedIdentityClientId string = managedIdentity.properties.clientId
output galleryName string = gallery.name
output galleryId string = gallery.id
output imageDefinitionName string = imageDefinition.name
output imageDefinitionId string = imageDefinition.id
output vnetId string = vnet.id
output vnetName string = vnet.name
output subnetId string = '${vnet.id}/subnets/${subnetName}'
output subnetName string = subnetName
output nsgId string = nsg.id
output resourceGroupName string = resourceGroup().name
output location string = location
