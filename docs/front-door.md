# Azure Front Door Standard setup

The VM NSG allows inbound TCP 80/443 only from the `AzureFrontDoor.Backend` service tag. Configure Front Door as the public HTTPS entry point and origin router. Do not open the VM NSG to `Internet`.

## 1. Collect origin details

After running `scripts/setup.ps1`, collect:
- Storage website hostname from `az storage account show --name <storage> --resource-group <rg> --query primaryEndpoints.web -o tsv` (remove the `https://` prefix).
- VM public IP from `az vm show -d --name secure-api-vm --resource-group <rg> --query publicIps -o tsv`.

## 2. Create a Standard profile and endpoint

In Azure Portal:
1. Create **Front Door and CDN profile**.
2. Choose **Azure Front Door Standard**.
3. Create an endpoint, for example `secure-static-api`.
4. Keep HTTPS enabled for the endpoint.

## 3. Add the static website origin

Create an origin group named `static-origin-group` and add an origin:
- Origin type: Custom
- Host name: the Storage static website hostname (for example `<storage>.zXX.web.core.windows.net`)
- Origin host header: same Storage static website hostname
- HTTP port: 80; HTTPS port: 443
- Enable origin.

The static website endpoint supports HTTPS. Use HTTPS as the origin protocol.

## 4. Add the VM API origin

Create an origin group named `api-origin-group` and add an origin:
- Origin type: Custom
- Host name: VM public IP address
- Origin host header: VM public IP address
- HTTP port: 80; HTTPS port: 443
- Enable origin.

For this project baseline, use HTTP to the VM origin while Front Door provides public HTTPS. The VM is still protected by the NSG service tag rule. For production, add TLS at the origin and set the origin protocol to HTTPS.

## 5. Create routes

Create two routes on the Front Door endpoint:

**API route**
- Origin group: `api-origin-group`
- Patterns to match: `/api/*`, `/health`, `/docs*`, `/openapi.json`
- Accepted protocols: HTTP and HTTPS
- Forwarding protocol: HTTP only
- Caching: Disabled

**Static route**
- Origin group: `static-origin-group`
- Patterns to match: `/*`
- Accepted protocols: HTTP and HTTPS
- Forwarding protocol: HTTPS only
- Caching: enabled/default

Place the API route ahead of the catch-all static route (Front Door evaluates the most specific pattern).

## 6. Test

Use the endpoint hostname shown in Front Door:

```bash
curl -i https://<endpoint>.azurefd.net/
curl -i https://<endpoint>.azurefd.net/health
curl -i https://<endpoint>.azurefd.net/api/data
```

A direct request to the VM public IP should fail from the public internet because its NSG only accepts traffic from `AzureFrontDoor.Backend`.

## Important origin validation

The service tag restricts network source to Front Door infrastructure, but it does not by itself prove that a request belongs to your particular Front Door profile. For stronger origin validation, configure an origin secret/header rule in Front Door and validate it at Nginx or in the API. Do not commit a shared secret to this repository. Also consider Private Link where supported by the chosen origin service.
