// Perf lab, learning copy in Bicep (T17, PL-REQ-004).
// Network + NSGs + one Viggen VM. Same names and CIDRs as infra/terraform/azure.
// Deploy into an existing, empty resource group (see infra/README.md).

@description('Azure region.')
param location string = 'swedencentral'

@description('Linux admin user.')
param adminUsername string = 'azureuser'

@description('SSH public key text for the admin user.')
param sshPublicKey string

@description('HTTPS URL of viggen.jar.')
param viggenJarUrl string

@description('VM size for Viggen.')
param viggenVmSize string = 'Standard_B1s'

param tags object = {
  project: 'perflab'
}

var vnetCidr = '10.20.0.0/16'
var cidr = {
  lb: '10.20.0.0/24'
  front: '10.20.1.0/24'
  app: '10.20.2.0/24'
  data: '10.20.3.0/24'
}

var denyAllIn = {
  name: 'deny-all-in'
  properties: {
    priority: 4096
    direction: 'Inbound'
    access: 'Deny'
    protocol: '*'
    sourcePortRange: '*'
    destinationPortRange: '*'
    sourceAddressPrefix: '*'
    destinationAddressPrefix: '*'
  }
}

resource nsgLb 'Microsoft.Network/networkSecurityGroups@2023-11-01' = {
  name: 'nsg-lb'
  location: location
  tags: tags
  properties: {
    securityRules: [
      {
        name: 'allow-http-in'
        properties: {
          priority: 100
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourcePortRange: '*'
          destinationPortRange: '80'
          sourceAddressPrefix: 'Internet'
          destinationAddressPrefix: cidr.lb
        }
      }
      denyAllIn
    ]
  }
}

resource nsgFront 'Microsoft.Network/networkSecurityGroups@2023-11-01' = {
  name: 'nsg-front'
  location: location
  tags: tags
  properties: {
    securityRules: [
      {
        name: 'allow-web-from-lb'
        properties: {
          priority: 100
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourcePortRange: '*'
          destinationPortRanges: [
            '80'
            '3000'
          ]
          sourceAddressPrefix: cidr.lb
          destinationAddressPrefix: cidr.front
        }
      }
      denyAllIn
    ]
  }
}

resource nsgApp 'Microsoft.Network/networkSecurityGroups@2023-11-01' = {
  name: 'nsg-app'
  location: location
  tags: tags
  properties: {
    securityRules: [
      {
        name: 'allow-viggen-from-lb'
        properties: {
          priority: 100
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourcePortRange: '*'
          destinationPortRange: '8080'
          sourceAddressPrefix: cidr.lb
          destinationAddressPrefix: cidr.app
        }
      }
      {
        name: 'allow-ssh-from-lb'
        properties: {
          priority: 110
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourcePortRange: '*'
          destinationPortRange: '22'
          sourceAddressPrefix: cidr.lb
          destinationAddressPrefix: cidr.app
        }
      }
      denyAllIn
    ]
  }
}

resource nsgData 'Microsoft.Network/networkSecurityGroups@2023-11-01' = {
  name: 'nsg-data'
  location: location
  tags: tags
  properties: {
    securityRules: [
      {
        name: 'allow-sql-amqp-from-app'
        properties: {
          priority: 100
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourcePortRange: '*'
          destinationPortRanges: [
            '1433'
            '5672'
          ]
          sourceAddressPrefix: cidr.app
          destinationAddressPrefix: cidr.data
        }
      }
      denyAllIn
    ]
  }
}

// Subnets inside the VNet resource, so they are created in one step.
resource vnet 'Microsoft.Network/virtualNetworks@2023-11-01' = {
  name: 'vnet-perflab'
  location: location
  tags: tags
  properties: {
    addressSpace: {
      addressPrefixes: [
        vnetCidr
      ]
    }
    subnets: [
      {
        name: 'snet-lb'
        properties: {
          addressPrefix: cidr.lb
          networkSecurityGroup: { id: nsgLb.id }
          defaultOutboundAccess: true
        }
      }
      {
        name: 'snet-front'
        properties: {
          addressPrefix: cidr.front
          networkSecurityGroup: { id: nsgFront.id }
          defaultOutboundAccess: true
        }
      }
      {
        name: 'snet-app'
        properties: {
          addressPrefix: cidr.app
          networkSecurityGroup: { id: nsgApp.id }
          defaultOutboundAccess: true
        }
      }
      {
        name: 'snet-data'
        properties: {
          addressPrefix: cidr.data
          networkSecurityGroup: { id: nsgData.id }
          privateEndpointNetworkPolicies: 'Enabled'
          defaultOutboundAccess: true
        }
      }
    ]
  }
}

resource nicViggen 'Microsoft.Network/networkInterfaces@2023-11-01' = {
  name: 'nic-viggen-1'
  location: location
  tags: tags
  properties: {
    ipConfigurations: [
      {
        name: 'ipconfig'
        properties: {
          privateIPAllocationMethod: 'Dynamic'
          subnet: {
            id: '${vnet.id}/subnets/snet-app'
          }
        }
      }
    ]
  }
}

var cloudInit = replace(loadTextContent('viggen-cloud-init.yaml'), '__JAR_URL__', viggenJarUrl)

resource vmViggen 'Microsoft.Compute/virtualMachines@2024-03-01' = {
  name: 'vm-viggen-1'
  location: location
  tags: union(tags, { color: 'blue' })
  properties: {
    hardwareProfile: {
      vmSize: viggenVmSize
    }
    osProfile: {
      computerName: 'viggen-blue-1'
      adminUsername: adminUsername
      customData: base64(cloudInit)
      linuxConfiguration: {
        disablePasswordAuthentication: true
        ssh: {
          publicKeys: [
            {
              path: '/home/${adminUsername}/.ssh/authorized_keys'
              keyData: sshPublicKey
            }
          ]
        }
      }
    }
    storageProfile: {
      imageReference: {
        publisher: 'Canonical'
        offer: 'ubuntu-24_04-lts'
        sku: 'server'
        version: 'latest'
      }
      osDisk: {
        createOption: 'FromImage'
        caching: 'ReadWrite'
        managedDisk: {
          storageAccountType: 'Standard_LRS'
        }
      }
    }
    networkProfile: {
      networkInterfaces: [
        {
          id: nicViggen.id
        }
      ]
    }
  }
}

output vnetName string = vnet.name
output viggenPrivateIp string = nicViggen.properties.ipConfigurations[0].properties.privateIPAddress
