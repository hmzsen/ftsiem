#!/usr/bin/env bash
# FTSIEM DEV - Wazuh all-in-one (Manager + Indexer + Dashboard), resmî kurulum asistanıyla.
# Kullanım: sudo bash install-wazuh-aio.sh
# Sürüm: WAZUH_MINOR değişkeni (varsayılan 4.14 kararlı hat). Kurulum öncesi resmî sürüm sayfasını doğrulayın:
#   https://documentation.wazuh.com/current/release-notes/
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "sudo ile çalıştırın." >&2; exit 1; }

WAZUH_MINOR="${WAZUH_MINOR:-4.14}"
WORKDIR=/opt/ftsiem-wazuh-install
mkdir -p "$WORKDIR" && cd "$WORKDIR"

mem_gb=$(awk '/MemTotal/ {printf "%d", $2/1024/1024}' /proc/meminfo)
if (( mem_gb < 14 )); then
  echo "UYARI: RAM ${mem_gb} GB. All-in-one için en az 16 GB önerilir." >&2
fi

echo ">> Wazuh ${WAZUH_MINOR} kurulum asistanı indiriliyor"
curl -fsSLO "https://packages.wazuh.com/${WAZUH_MINOR}/wazuh-install.sh"
# İndirilen betiği çalıştırmadan önce incelemeniz önerilir: less wazuh-install.sh
bash ./wazuh-install.sh -a 2>&1 | tee "$WORKDIR/install.log"

echo
echo "=== Admin bilgileri (install.log içinde 'admin' araması) ==="
grep -iE "User:|Password:" "$WORKDIR/install.log" | tail -n 4 || true
echo "Dashboard: https://$(hostname -I | awk '{print $1}')"
echo "Parolayı güvenli yere kaydedin; ardından $WORKDIR/install.log dosyasını silin."
cat <<'MSG'

APP-01'in Wazuh'a erişebilmesi için (IP'yi kendinize göre değiştirin):
  sudo ufw allow from <APP-01 IP> to any port 55000 proto tcp
  sudo ufw allow from <APP-01 IP> to any port 9200  proto tcp
Agent'lar için:
  sudo ufw allow 1514/tcp && sudo ufw allow 1515/tcp
Dashboard için:
  sudo ufw allow 443/tcp
MSG
