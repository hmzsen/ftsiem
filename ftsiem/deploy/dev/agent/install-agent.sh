#!/usr/bin/env bash
# FTSIEM DEV - Linux test endpoint'ine Wazuh Agent kurar.
# Kullanım: sudo WAZUH_MANAGER=<WAZ-01 IP> [WAZUH_MINOR=4.14] bash install-agent.sh
set -euo pipefail
[[ $EUID -eq 0 ]] || { echo "sudo ile çalıştırın." >&2; exit 1; }
: "${WAZUH_MANAGER:?WAZUH_MANAGER=<manager IP> verin}"
WAZUH_MINOR="${WAZUH_MINOR:-4.14}"
AGENT_NAME="${WAZUH_AGENT_NAME:-$(hostname)}"

export DEBIAN_FRONTEND=noninteractive
apt-get update -y && apt-get install -y curl gnupg apt-transport-https

curl -fsSL https://packages.wazuh.com/key/GPG-KEY-WAZUH | gpg --dearmor -o /usr/share/keyrings/wazuh.gpg
echo "deb [signed-by=/usr/share/keyrings/wazuh.gpg] https://packages.wazuh.com/${WAZUH_MINOR%%.*}.x/apt/ stable main" \
  > /etc/apt/sources.list.d/wazuh.list
apt-get update -y

# Agent sürümü Manager sürümünü AŞMAMALIDIR. Gerekirse: apt-get install wazuh-agent=<sürüm>
WAZUH_MANAGER="${WAZUH_MANAGER}" WAZUH_AGENT_NAME="${AGENT_NAME}" apt-get install -y wazuh-agent

systemctl daemon-reload
systemctl enable --now wazuh-agent
systemctl --no-pager status wazuh-agent | head -n 5

echo "Tamam. Dashboard > Agents bölümünde '${AGENT_NAME}' Active görünmeli."
echo "Test alarmı için: ssh olmayan_kullanici@localhost   (birkaç kez, başarısız giriş)"
