#!/usr/bin/env bash
# FTSIEM DEV - ortak ilk kurulum (Ubuntu 24.04). Her VM'de bir kez çalıştırın.
# Kullanım: sudo bash bootstrap-common.sh [HOSTNAME]
set -euo pipefail

if [[ $EUID -ne 0 ]]; then echo "root olarak çalıştırın (sudo)." >&2; exit 1; fi
. /etc/os-release
if [[ "${ID}" != "ubuntu" || "${VERSION_ID}" != "24.04" ]]; then
  echo "UYARI: Bu betik Ubuntu 24.04 için yazıldı (bulunan: ${PRETTY_NAME})." >&2
fi

[[ -n "${1:-}" ]] && hostnamectl set-hostname "$1"

export DEBIAN_FRONTEND=noninteractive
apt-get update -y
apt-get install -y ca-certificates curl gnupg git ufw chrony unzip jq htop net-tools

# --- Zaman senkronizasyonu (SIEM/evidence için kritik) ---
systemctl enable --now chrony
chronyc tracking | head -n 3 || true

# --- Docker Engine (resmî depo) ---
if ! command -v docker >/dev/null 2>&1; then
  install -m 0755 -d /etc/apt/keyrings
  curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  chmod a+r /etc/apt/keyrings/docker.asc
  echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu ${VERSION_CODENAME} stable" \
    > /etc/apt/sources.list.d/docker.list
  apt-get update -y
  apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
  systemctl enable --now docker
fi
# sudo ile çağıran kullanıcıyı docker grubuna ekle (yeniden giriş gerekir)
[[ -n "${SUDO_USER:-}" ]] && usermod -aG docker "${SUDO_USER}" || true

# --- Güvenlik duvarı: varsayılan kapalı, yalnız SSH ---
ufw default deny incoming
ufw default allow outgoing
ufw allow 22/tcp
ufw --force enable

# --- SSH sertleştirme (anahtarınız yüklüyse parolayı kapatın) ---
cat > /etc/ssh/sshd_config.d/99-ftsiem.conf <<'EOF'
PermitRootLogin no
# Anahtar girişini doğruladıktan SONRA şu satırı açın:
# PasswordAuthentication no
EOF
systemctl reload ssh || true

# --- Vm.max_map_count (Wazuh Indexer için; zararsızdır) ---
echo 'vm.max_map_count=262144' > /etc/sysctl.d/99-ftsiem.conf
sysctl --system >/dev/null

cat <<'MSG'

Hazır. Sonraki adım: sunucunun rolüne göre ftsiem/deploy/dev/<rol> altındaki kurulum.
Ek port açmak için örnek (IP'yi kendinize göre değiştirin):
  sudo ufw allow from 10.0.0.0/24 to any port 5432 proto tcp
Docker grubu için oturumu kapatıp açın.
MSG
