# Azure Secure Static Website with Backend API

A separately packaged implementation of the Azure project brief: static website hosting with Azure Blob Storage, a Python API on an Ubuntu VM, network isolation, Key Vault secrets, ARM infrastructure-as-code, and PowerShell deployment automation.

## Architecture

The static site is hosted by the Storage Account static website endpoint. Azure Front Door Standard is the intended public HTTPS entry point and CDN: it routes website traffic to the static website origin and `/api/*` traffic to the VM origin. The VM Network Security Group accepts web traffic only from the `AzureFrontDoor.Backend` service tag, so clients cannot call the VM public IP directly. SSH/RDP are not exposed.

```mermaid
flowchart TD
  U[Browser] -->|HTTPS| FD[Azure Front Door Standard]
  FD -->|/*| SW[Blob Storage static website]
  FD -->|/api/* and /health| VM[Ubuntu VM - Nginx]
  VM --> API[FastAPI on localhost:8000]
  VM -. managed identity .-> KV[Azure Key Vault]
  FD -. origin traffic only .-> NSG[VM Network Security Group]
  NSG --> VM
```

> The ARM template provisions the storage account, Key Vault, VNet/subnets, NSG, public IP, NIC and Ubuntu VM. Front Door is configured as a separate edge layer because the assignment requires the API to be reachable from the website while blocking direct access to the VM. See [Front Door setup](docs/front-door.md).

## Repository layout

- `infra/deploy.json` — ARM template for Azure resources.
- `scripts/setup.ps1` — deploys the ARM template, configures Key Vault access and uploads the static website.
- `scripts/install-api.sh` — installs the API and Nginx on the VM.
- `backend/` — FastAPI application and dependencies.
- `frontend/` — static portfolio/demo page and API client.
- `.github/workflows/validate.yml` — validates Python, ARM JSON and shell scripts on pushes and pull requests.
- `docs/` — architecture, security and deployment notes.

## Prerequisites

- Azure subscription and a resource group.
- Azure CLI, PowerShell 7+, and an authenticated Azure session (`az login`).
- An Azure region supporting the selected VM size and Azure Front Door Standard.
- A globally unique lowercase Storage Account name (3–24 characters).
- A globally unique Key Vault name (3–24 characters).
- Front Door setup permissions if enabling the public HTTPS edge.

## Deploy the infrastructure

Open PowerShell from the repository root:

```powershell
Connect-AzAccount # optional if you use Azure CLI login only
az login
az account set --subscription "<SUBSCRIPTION_ID>"
./scripts/setup.ps1 -ResourceGroup "secure-static-api-rg" -Location "eastus" -StorageAccountName "<unique-storage-name>" -KeyVaultName "<unique-keyvault-name>"
```

The script creates the resource group if needed, deploys `infra/deploy.json`, grants the VM managed identity the Key Vault Secrets User role, stores a sample secret, uploads the website to the static website container, and installs the API service on the VM.

The template uses a small Ubuntu VM and a Standard public IP. Azure VM, Storage, Key Vault and Front Door charges may apply. Review the parameters and pricing before deployment. Delete the resource group when finished to avoid ongoing costs.

## Configure HTTPS and API routing with Front Door

Follow [docs/front-door.md](docs/front-door.md) to create an Azure Front Door Standard profile with:
- Static website origin for the Blob Storage website endpoint.
- API origin for the VM public IP.
- A route for `/api/*` and `/health` to the VM.
- A default route for the static website.
- HTTPS at the Front Door endpoint.

The VM NSG allows inbound TCP 80/443 only from Azure Front Door's backend service tag. The VM's public IP is not a public API endpoint. The API listens on loopback behind Nginx.

## Verify

After Front Door is configured, open the Front Door endpoint:

- `https://<front-door-endpoint>.azurefd.net/` — website.
- `https://<front-door-endpoint>.azurefd.net/health` — health check.
- `https://<front-door-endpoint>.azurefd.net/api/data` — sample API response.

Calling `http://<VM_PUBLIC_IP>/api/data` directly should fail because the NSG only allows Front Door backend traffic.

## Security notes

- No SSH/RDP inbound rule is created. Use Azure Bastion or an approved private administration path; do not open port 22 to the internet.
- The API is bound to `127.0.0.1:8000`; Nginx proxies requests from Front Door.
- The VM has a system-assigned managed identity. Key Vault access is granted with RBAC; no Key Vault credential is stored in source code.
- CORS is restricted to the configured Front Door/site origin. CORS is a browser control, not a substitute for network access controls.
- The VM NSG uses the `AzureFrontDoor.Backend` service tag. For stronger origin validation, configure the expected Front Door ID in the API service environment as documented in [security.md](docs/security.md).
- The private subnet is provisioned as a reserved subnet for future isolated data services; the VM is attached to the public subnet but its application port is protected by the NSG.

## Local development

```bash
python -m venv .venv
# Windows: .venv\\Scripts\\activate
# Linux/macOS: source .venv/bin/activate
pip install -r backend/requirements.txt
uvicorn backend.main:app --reload
```

Open `http://127.0.0.1:8000/docs` for the local API docs. The local frontend can be opened directly, but browser CORS configuration should be set to the local origin when testing from a local web server.

## Assignment deliverables checklist

- [x] Static website source for Blob Storage hosting.
- [x] Python backend API source.
- [x] ARM template for Storage, VM, VNet, subnets, NSG and Key Vault.
- [x] PowerShell deployment automation.
- [x] Key Vault and managed identity integration.
- [x] Network architecture diagram and documented traffic flow.
- [x] GitHub Actions validation workflow.
- [ ] Actual Azure deployment and live HTTPS/API verification — requires the owner's Azure subscription and Front Door setup.

This repository contains deployable project code and infrastructure definitions. A successful GitHub workflow does not mean Azure resources have already been deployed.
