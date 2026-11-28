# FTSIEM - Wazuh Tabanlı SIEM Platformu (Özel Katman)

Bu klasör (`/ftsiem`) Wazuh fork'unun **üzerine eklenen** tüm özel geliştirmeleri içerir:
servisler, dağıtım betikleri, kural paketleri, dokümanlar. Wazuh kaynak kodu (`/src`, `/framework`, ...) bu
klasörün dışındadır ve mümkün olduğunca **değiştirilmez** (upstream ile birleştirme kolay kalsın diye).

> Durum: **DEV bootstrap** (Faz 1). Tasarım dokümanları: `docs/` klasörü.

## Klasör yapısı

```text
ftsiem/
  README.md
  docs/
    DEV_SERVERS.md        # DEV sunucu listesi, kaynaklar, ağ/port
    BRANCHING.md          # branch ve upstream (Wazuh) senkron stratejisi
  deploy/dev/
    bootstrap-common.sh   # her Ubuntu 24.04 VM'de ilk çalıştırılır
    waz/install-wazuh-aio.sh   # FTSIEM-DEV-WAZ-01: Wazuh all-in-one
    db/                   # FTSIEM-DEV-DB-01: PostgreSQL (docker compose)
    obj/                  # FTSIEM-DEV-OBJ-01: MinIO (docker compose)
    app/                  # FTSIEM-DEV-APP-01: API + Portal (docker compose)
    agent/install-agent.sh     # FTSIEM-DEV-AGT-01: test endpoint
  services/
    api/                  # SIEM API (iskelet)
    portal/               # SIEM Portal (iskelet)
```

## Hızlı başlangıç (VMware üzerinde Ubuntu 24.04 sunucular)

Sunucu sayısı ve kaynaklar: [`docs/DEV_SERVERS.md`](docs/DEV_SERVERS.md).

Her sunucuda:

```bash
sudo apt-get update && sudo apt-get install -y git
git clone https://github.com/hmzsen/ftsiem.git
cd ftsiem && git checkout ftsiem/dev-bootstrap     # birleştirilene kadar
sudo bash ftsiem/deploy/dev/bootstrap-common.sh    # Docker, chrony, ufw, temel ayarlar
```

Sonra rolüne göre **yalnızca birini** çalıştır:

| Sunucu | Komut |
|---|---|
| WAZ-01 | `sudo bash ftsiem/deploy/dev/waz/install-wazuh-aio.sh` |
| DB-01 | `cd ftsiem/deploy/dev/db && cp .env.example .env && nano .env && docker compose up -d` |
| OBJ-01 | `cd ftsiem/deploy/dev/obj && cp .env.example .env && nano .env && docker compose up -d` |
| APP-01 | `cd ftsiem/deploy/dev/app && cp .env.example .env && nano .env && docker compose up -d --build` |
| AGT-01 | `sudo WAZUH_MANAGER=<WAZ-01 IP> bash ftsiem/deploy/dev/agent/install-agent.sh` |

Kurulum sırası: **DB → OBJ → WAZ → APP → AGT**. Ayrıntı ve doğrulama adımları `docs/DEV_SERVERS.md` içinde.

## Güvenlik notu (DEV)

-   `.env` dosyaları repoya girmez (`.gitignore`'da). Örnek değerler yalnızca `.env.example` içindedir ve **değiştirilmelidir**.
-   DEV ortamına gerçek müşteri/üretim logu alınmaz; yalnızca sentetik veri.
-   Bu betikler DEV içindir; PROD için ayrı hardening ve secret yönetimi (Vault) uygulanır.
