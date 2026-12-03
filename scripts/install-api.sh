#!/usr/bin/env bash
set -euo pipefail

APP_DIR="/opt/azure-static-api"
REPO_RAW="https://raw.githubusercontent.com/sandrastanali/azure-secure-static-website-backend-api/main"

apt-get update
DEBIAN_FRONTEND=noninteractive apt-get install -y python3-venv python3-pip nginx curl

id azureapi >/dev/null 2>&1 || useradd --system --home "$APP_DIR" --shell /usr/sbin/nologin azureapi
mkdir -p "$APP_DIR"
curl -fsSL "$REPO_RAW/backend/main.py" -o "$APP_DIR/main.py"
curl -fsSL "$REPO_RAW/backend/requirements.txt" -o "$APP_DIR/requirements.txt"
python3 -m venv "$APP_DIR/venv"
"$APP_DIR/venv/bin/pip" install --upgrade pip
"$APP_DIR/venv/bin/pip" install -r "$APP_DIR/requirements.txt"
chown -R azureapi:azureapi "$APP_DIR"

cat >/etc/systemd/system/azure-static-api.service <<'UNIT'
[Unit]
Description=Azure Static Website FastAPI backend
After=network-online.target
Wants=network-online.target

[Service]
User=azureapi
Group=azureapi
WorkingDirectory=/opt/azure-static-api
Environment=KEY_VAULT_URL=
Environment=CORS_ALLOWED_ORIGINS=*
ExecStart=/opt/azure-static-api/venv/bin/uvicorn main:app --host 127.0.0.1 --port 8000
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
UNIT

cat >/etc/nginx/sites-available/azure-static-api <<'NGINX'
server {
    listen 80 default_server;
    server_name _;
    server_tokens off;
    client_max_body_size 1m;

    location = /health {
        proxy_pass http://127.0.0.1:8000/health;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    }

    location / {
        proxy_pass http://127.0.0.1:8000;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
    }
}
NGINX

rm -f /etc/nginx/sites-enabled/default
ln -sf /etc/nginx/sites-available/azure-static-api /etc/nginx/sites-enabled/azure-static-api
nginx -t
systemctl daemon-reload
systemctl enable --now azure-static-api
systemctl enable --now nginx
