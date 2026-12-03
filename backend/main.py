"""FastAPI service for the Azure static-site + VM API assignment."""

import os
from functools import lru_cache

from fastapi import FastAPI, HTTPException, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

app = FastAPI(
    title="Azure Static Website Backend API",
    description="Sample API hosted on an Ubuntu VM behind Nginx and Azure Front Door.",
    version="1.0.0",
)

allowed_origins = [
    origin.strip()
    for origin in os.getenv("CORS_ALLOWED_ORIGINS", "http://localhost:5500").split(",")
    if origin.strip()
]
app.add_middleware(
    CORSMiddleware,
    allow_origins=allowed_origins,
    allow_credentials=False,
    allow_methods=["GET"],
    allow_headers=["Content-Type", "X-Azure-FDID"],
)


@app.middleware("http")
async def verify_front_door_origin(request: Request, call_next):
    """Optionally require the expected Front Door ID at the origin."""
    expected_id = os.getenv("EXPECTED_FRONTDOOR_ID", "").strip()
    if expected_id and request.url.path != "/health":
        supplied_id = request.headers.get("X-Azure-FDID", "")
        if supplied_id.lower() != expected_id.lower():
            return JSONResponse(status_code=403, content={"detail": "Request must come through the approved edge"})
    return await call_next(request)


@lru_cache(maxsize=1)
def get_key_vault_message() -> str | None:
    """Read the optional greeting secret using the VM's managed identity."""
    vault_url = os.getenv("KEY_VAULT_URL", "").strip()
    if not vault_url:
        return None
    try:
        from azure.identity import DefaultAzureCredential
        from azure.keyvault.secrets import SecretClient

        credential = DefaultAzureCredential()
        client = SecretClient(vault_url=vault_url, credential=credential)
        secret = client.get_secret("ApiGreeting")
        return secret.value
    except Exception:
        # Keep the API available if the optional secret is not configured yet.
        return None


@app.get("/health")
async def health():
    return {"status": "healthy", "service": "azure-static-site-api"}


@app.get("/api/data")
async def get_data():
    greeting = get_key_vault_message() or "Hello from the Azure VM backend API"
    return {
        "message": greeting,
        "project": "Azure Secure Static Website with Backend API",
        "source": "FastAPI on Ubuntu Linux VM",
        "items": [
            {"id": 1, "name": "Blob Storage static website"},
            {"id": 2, "name": "Linux VM backend API"},
            {"id": 3, "name": "Azure Key Vault secret integration"},
        ],
    }


@app.get("/")
async def root():
    return {"service": "Azure Static Website Backend API", "docs": "/docs"}
