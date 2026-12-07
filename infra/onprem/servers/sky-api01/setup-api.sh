#!/bin/bash
# setup-api.sh — SKY-API01 full setup
# FastAPI + Uvicorn + auditd + ufw
# Usage: sudo bash setup-api.sh

set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_USER="skyapi"
APP_DIR="/home/$APP_USER/skylogis-api"

echo "=============================================="
echo " SKY-API01: Customer API setup"
echo " $(date '+%Y-%m-%d %H:%M:%S')"
echo "=============================================="
echo ""

# ==============================================
# Step 1: Install dependencies
# ==============================================
echo "[1/6] Installing Python dependencies..."
apt-get update -qq
apt-get install -y -qq python3-pip python3-venv auditd > /dev/null 2>&1
echo "  System packages installed."

# ==============================================
# Step 2: Deploy application
# ==============================================
echo "[2/6] Deploying application..."
mkdir -p "$APP_DIR/logs"

cp "$SCRIPT_DIR/customer_api.py" "$APP_DIR/"
cp "$SCRIPT_DIR/partner_auth.py" "$APP_DIR/"
cp "$SCRIPT_DIR/main.py" "$APP_DIR/"
cp "$SCRIPT_DIR/api.env" "$APP_DIR/"

chown -R "$APP_USER:$APP_USER" "$APP_DIR"
chmod 600 "$APP_DIR/api.env"   # DB 비밀번호 2개(customer_api·partner_api) — skyapi만 읽기

sudo -u "$APP_USER" python3 -m venv "$APP_DIR/venv"
sudo -u "$APP_USER" "$APP_DIR/venv/bin/pip" install --quiet \
  fastapi uvicorn pymysql python-dotenv bcrypt
echo "  Application deployed to $APP_DIR."

# ==============================================
# Step 3: Systemd service
# ==============================================
echo "[3/6] Creating systemd service..."
cat > /etc/systemd/system/skylogis-api.service <<EOF
[Unit]
Description=SKY-API01 Customer API (FastAPI)
After=network.target

[Service]
Type=simple
User=$APP_USER
WorkingDirectory=$APP_DIR
ExecStart=$APP_DIR/venv/bin/uvicorn main:app --host 10.20.30.30 --port 5000 --access-log
Restart=on-failure
RestartSec=5
EnvironmentFile=$APP_DIR/api.env

[Install]
WantedBy=multi-user.target
EOF

systemctl daemon-reload
systemctl enable skylogis-api
systemctl restart skylogis-api   # restart: 재배포 시에도 새 ExecStart(main:app)로 교체됨
echo "  Service started."

# ==============================================
# Step 4: Auditd rules
# ==============================================
echo "[4/6] Configuring auditd rules..."
cat > /etc/audit/rules.d/skylogis-api.rules <<EOF
-w /home/skyapi/skylogis-api/customer_api.py -p wa -k skylogis_api_change
-w /home/skyapi/skylogis-api/partner_auth.py -p wa -k skylogis_api_change
-w /home/skyapi/skylogis-api/main.py -p wa -k skylogis_api_change
-w /home/skyapi/skylogis-api/api.env -p r -k skylogis_api_cred
EOF

systemctl restart auditd
echo "  Auditd rules applied."

# ==============================================
# Step 5: UFW firewall
# ==============================================
echo "[5/6] Configuring UFW..."
ufw allow from 10.20.30.10 to any port 22 proto tcp comment 'DC SSH mgmt'
ufw allow from 10.30.20.10 to any port 5000 proto tcp comment 'Web EC2 -> API'
ufw default deny incoming
ufw --force enable
echo "  UFW configured."

# ==============================================
# Step 6: Verification
# ==============================================
echo "[6/6] Verifying..."
echo ""

echo "--- Service status ---"
systemctl is-active skylogis-api || true

echo ""
echo "--- API test ---"
sleep 2
curl -s -o /dev/null -w "customer HTTP %{http_code}\n" http://10.20.30.30:5000/api/customer/1 || true
# 파트너 인증 배선 확인(존재하지 않는 계정 → FAILURE, 부작용 없음)
curl -s -w " <- partner auth\n" -X POST http://10.20.30.30:5000/api/partner/auth \
  -H 'Content-Type: application/json' \
  -d '{"login_id":"__smoketest__","password":"x"}' || true
echo ""

echo ""
echo "--- Auditd rules ---"
auditctl -l | grep skylogis || true

echo ""
echo "--- UFW status ---"
ufw status numbered

echo ""
echo "=============================================="
echo " Setup complete!"
echo "=============================================="
