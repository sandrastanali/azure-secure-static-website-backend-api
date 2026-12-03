# Security design

## Network boundary

- VM is attached to the `public-subnet` because the selected Front Door origin pattern uses a public VM origin.
- The NSG permits TCP 80 and 443 only from the `AzureFrontDoor.Backend` service tag.
- No inbound SSH (22) or RDP (3389) rule is present.
- The private subnet is reserved for a future database or internal service.
- Use Azure Bastion or a private administration path for maintenance; never add a broad Internet SSH rule for convenience.

## Application boundary

- Uvicorn binds to `127.0.0.1:8000`; Nginx is the only network-facing process on the VM.
- CORS is configured for the public site origin. CORS is not authentication and does not prevent non-browser clients.
- The VM uses a system-assigned managed identity to access Key Vault.
- The optional `EXPECTED_FRONTDOOR_ID` setting can be used to verify the Front Door identifier header at the origin. Configure this only after confirming the exact header behavior in the selected Front Door SKU.

## Secret handling

- Store application secrets in Key Vault.
- Assign the VM identity the **Key Vault Secrets User** role at vault scope.
- Never place credentials, private keys, or secret values in GitHub source files.
- The sample `ApiGreeting` secret is a demonstration value, not a production credential.

## Production hardening still recommended

- Use HTTPS between Front Door and the VM origin with a trusted certificate.
- Restrict Key Vault network access using a private endpoint where practical.
- Enable Front Door WAF, diagnostic settings, VM monitoring, OS patching and backups.
- Add authentication and authorization to non-public API operations.
- Review Azure costs and service availability before deployment.
