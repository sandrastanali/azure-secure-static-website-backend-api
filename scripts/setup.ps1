[CmdletBinding()]
param(
    [Parameter(Mandatory=$true)][string]$ResourceGroup,
    [Parameter(Mandatory=$true)][string]$StorageAccountName,
    [Parameter(Mandatory=$true)][string]$KeyVaultName,
    [string]$Location = "eastus",
    [string]$AdminUsername = "azureadmin",
    [string]$SshPublicKeyPath = "$HOME/.ssh/id_ed25519.pub",
    [string]$VmSize = "Standard_B1ms"
)

$ErrorActionPreference = "Stop"

function Assert-AzCli {
    if (-not (Get-Command az -ErrorAction SilentlyContinue)) {
        throw "Azure CLI is required. Install it from https://learn.microsoft.com/cli/azure/install-azure-cli"
    }
    az account show --only-show-errors | Out-Null
    if ($LASTEXITCODE -ne 0) { throw "Run 'az login' and select a subscription before continuing." }
}

Assert-AzCli
if (-not (Test-Path $SshPublicKeyPath)) {
    throw "SSH public key not found at $SshPublicKeyPath. Generate one with: ssh-keygen -t ed25519"
}

$sshKey = (Get-Content $SshPublicKeyPath -Raw).Trim()
$StorageAccountName = $StorageAccountName.ToLowerInvariant()
$KeyVaultName = $KeyVaultName.ToLowerInvariant()
$parameters = @{
    storageAccountName = $StorageAccountName
    keyVaultName = $KeyVaultName.ToLowerInvariant()
    adminUsername = $AdminUsername
    sshPublicKey = $sshKey
    vmSize = $VmSize
}

az group create --name $ResourceGroup --location $Location --only-show-errors | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Resource group creation failed." }

$parameterFile = Join-Path $env:TEMP ("azure-project-parameters-" + [guid]::NewGuid() + ".json")
try {
    $parameterValues = @{}
    foreach ($entry in $parameters.GetEnumerator()) {
        $parameterValues[$entry.Key] = @{ value = $entry.Value }
    }
    $parameterDocument = @{ '$schema' = 'https://schema.management.azure.com/schemas/2019-04-01/deploymentParameters.json#'; contentVersion = '1.0.0.0'; parameters = $parameterValues }
    $parameterJson = $parameterDocument | ConvertTo-Json -Depth 10
    [System.IO.File]::WriteAllText($parameterFile, $parameterJson, [System.Text.UTF8Encoding]::new($false))

    az deployment group create --resource-group $ResourceGroup --template-file (Join-Path $PSScriptRoot "../infra/deploy.json") --parameters "@$parameterFile" --name "secure-static-api-deploy" --only-show-errors
    if ($LASTEXITCODE -ne 0) { throw "ARM deployment failed." }
}
finally {
    Remove-Item $parameterFile -ErrorAction SilentlyContinue
}

$storageEndpoint = az storage account show --name $StorageAccountName --resource-group $ResourceGroup --query primaryEndpoints.web -o tsv
$vaultUri = az keyvault show --name $KeyVaultName --resource-group $ResourceGroup --query properties.vaultUri -o tsv
$vmId = az vm show --name "secure-api-vm" --resource-group $ResourceGroup --query identity.principalId -o tsv
$vmIp = az vm show -d --name "secure-api-vm" --resource-group $ResourceGroup --query publicIps -o tsv

if (-not $vmId) { throw "Could not retrieve the VM managed identity." }
$vaultId = az keyvault show --name $KeyVaultName --resource-group $ResourceGroup --query id -o tsv
$storageId = az storage account show --name $StorageAccountName --resource-group $ResourceGroup --query id -o tsv
$callerId = az ad signed-in-user show --query id -o tsv
if (-not $callerId) { throw "Could not identify the signed-in Azure user for role assignments." }

# Grant the deploying user the data-plane permissions needed by the remaining steps.
az role assignment create --assignee-object-id $callerId --assignee-principal-type User --role "Key Vault Secrets Officer" --scope $vaultId --only-show-errors | Out-Null
if ($LASTEXITCODE -ne 0) { Write-Warning "Could not grant Key Vault Secrets Officer. Verify your Azure RBAC permissions." }
az role assignment create --assignee-object-id $callerId --assignee-principal-type User --role "Storage Blob Data Contributor" --scope $storageId --only-show-errors | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Could not grant Storage Blob Data Contributor. Verify your Azure RBAC permissions." }

# Grant the VM's managed identity read-only access to the sample secret.
az role assignment create --assignee-object-id $vmId --assignee-principal-type ServicePrincipal --role "Key Vault Secrets User" --scope $vaultId --only-show-errors | Out-Null
if ($LASTEXITCODE -ne 0) { Write-Warning "Could not grant the VM Key Vault role; verify RBAC permissions." }

Start-Sleep -Seconds 30
az keyvault secret set --vault-name $KeyVaultName --name "ApiGreeting" --value "Hello from Azure Key Vault" --only-show-errors | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Could not create the sample Key Vault secret. Wait for RBAC propagation and rerun this step." }

az vm run-command invoke --resource-group $ResourceGroup --name "secure-api-vm" --command-id RunShellScript --scripts "curl -fsSL https://raw.githubusercontent.com/sandrastanali/azure-secure-static-website-backend-api/main/scripts/install-api.sh | bash" --only-show-errors | Out-Null
if ($LASTEXITCODE -ne 0) { throw "API installation on the VM failed." }

az vm run-command invoke --resource-group $ResourceGroup --name "secure-api-vm" --command-id RunShellScript --scripts "sed -i 's|^Environment=KEY_VAULT_URL=.*|Environment=KEY_VAULT_URL=$vaultUri|' /etc/systemd/system/azure-static-api.service && systemctl daemon-reload && systemctl restart azure-static-api" --only-show-errors | Out-Null

$frontendPath = Join-Path $PSScriptRoot "../frontend"
az storage blob upload-batch --account-name $StorageAccountName --destination '$web' --source $frontendPath --auth-mode login --overwrite --only-show-errors
if ($LASTEXITCODE -ne 0) { throw "Static website upload failed. Ensure you have Storage Blob Data Contributor access." }

Write-Host ""
Write-Host "Infrastructure and application deployment completed."
Write-Host "Static website origin: $storageEndpoint"
Write-Host "VM public IP (origin only; direct public access is blocked by NSG): $vmIp"
Write-Host "Key Vault URI: $vaultUri"
Write-Host "Next: configure Azure Front Door using docs/front-door.md."
Write-Host "If a data-plane role was just assigned, allow additional time for Azure RBAC propagation before retrying uploads or Key Vault access."
