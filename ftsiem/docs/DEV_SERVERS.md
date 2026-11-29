# DEV Sunucu Planı (VMware / Ubuntu 24.04 LTS)

Amaç: hızlı kurulabilen, az sunuculu, ama ileride PROD topolojisine (bkz. altyapı dokümanı v2.0) evrilebilen DEV ortamı.

## Gerekli sunucular

**Çekirdek: 5 VM.** Frontend ve backend DEV'de aynı sunucuda (Docker Compose) çalışır; ayrı sunucu gerekmez.

| # | Hostname | Rol | vCPU | RAM | Disk | Not |
|---|---|---|---|---|---|---|
| 1 | FVT-DEV-WAZ-MGR-01 | Wazuh all-in-one (Manager + Indexer + Dashboard) | 8 | 16 GB | 300 GB | Resmî kurulum asistanı; en ağır sunucu |
| 2 | FVT-DEV-APP-01 | SIEM API + Portal (frontend/backend) + ileride Alert/Reporting/Evidence | 4 | 8 GB | 100 GB | Docker Compose |
| 3 | FVT-DEV-PG-01 | PostgreSQL | 2 | 4 GB | 60 GB | Docker Compose |
| 4 | FVT-DEV-OBJ-01 | SeaweedFS S3 (Object Lock testi) + ileride TSA prototipi | 2 | 4 GB | 200 GB | Docker Compose (MinIO Docker Hub imajlarını kaldırdığı için SeaweedFS) |
| 5 | FVT-DEV-AGT-LNX-01 | Test endpoint (Wazuh Agent) | 2 | 2 GB | 30 GB | Log üretmek için |

Toplam çekirdek: **18 vCPU, 34 GB RAM, ~690 GB disk.**

**İsteğe bağlı (sonra):**

| Hostname | Rol | vCPU | RAM | Disk | Ne zaman |
|---|---|---|---|---|---|
| FVT-DEV-GIT-01 | Self-hosted GitHub runner (Wazuh derlemesi için) | 8 | 16 GB | 250 GB | Wazuh C kodunu derlemeye başlayınca |
| FVT-DEV-AGT-WIN-01 | Windows test endpoint (AD/Sysmon logları) | 4 | 8 GB | 80 GB | Windows kural paketi sprintinde |
| FVT-DEV-MON-01 | Prometheus + Grafana | 2 | 4 GB | 60 GB | Monitoring sprintinde |

> RAM/disk değerleri DEV içindir. Wazuh Indexer en az 8 GB RAM ister; bu VM'de RAM'i 16 GB'ın altına indirmeyin.
> Hepsi aynı VLAN/portgroup'ta olabilir; PROD'daki ayrım DEV'de zorunlu değildir.

## Ağ ve portlar (VM'ler arası)

| Kaynak | Hedef | Port | Amaç |
|---|---|---|---|
| AGT-01 | WAZ-01 | 1514/tcp, 1515/tcp | Agent iletişimi ve kayıt |
| APP-01 | WAZ-01 | 55000/tcp, 9200/tcp | Wazuh API ve Indexer (yalnızca APP-01 IP'sinden) |
| APP-01 | PG-01 | 5432/tcp | Veritabanı (yalnızca APP-01 IP'sinden) |
| APP-01 | OBJ-01 | 8333/tcp | S3 API (SeaweedFS) |
| Tarayıcınız | WAZ-01 | 443/tcp | Wazuh Dashboard |
| Tarayıcınız | APP-01 | 8080/tcp (portal), 8081/tcp (api) | Portal ve API |
| Yönetim | hepsi | 22/tcp | SSH |
| Hepsi | NTP/DNS | 123/udp, 53 | Zaman ve isim çözümleme |

`bootstrap-common.sh` ufw'yi açar ve yalnızca SSH'a izin verir; rol betikleri/compose ek portları **sizin belirttiğiniz IP'lere** açmanız için `ufw` komut örneği basar (IP'leri bilmediğimiz için otomatik açılmaz).

## Kurulum sırası ve doğrulama

1. **Her VM:** Ubuntu 24.04, statik IP, hostname ayarı, SSH anahtarı. `bootstrap-common.sh` çalıştır.
2. **PG-01:** `docker compose up -d` → `docker compose ps` healthy.
3. **OBJ-01:** `docker compose up -d`, ardından Object Lock testi: `S3_ENDPOINT=http://127.0.0.1:8333 S3_ACCESS_KEY=... S3_SECRET_KEY=... bash test-object-lock.sh`. Test KALIRSA bu depolama kanıt arşivi için uygun değildir (bkz. altyapı dokümanı, nesne depolama kararı).
4. **WAZ-MGR-01:** `install-wazuh-aio.sh` → betik sonunda yazdırılan admin parolasını güvenli yere kaydedin. Dashboard: `https://WAZ-01`.
5. **APP-01:** `.env` içinde PG/OBJ/WAZ adreslerini girin → `docker compose up -d --build`. Kontrol: `curl http://APP-01:8081/health` → `{"status":"ok"}`.
6. **AGT-01:** `install-agent.sh` → Dashboard'da agent "Active" görünmeli.
7. Test: AGT-01'de başarısız SSH girişi üretin (`ssh yok@localhost`) → Dashboard'da alarm.

## Resmî sürüm uyarısı

Bu betikler varsayılan olarak Wazuh **4.14** kararlı hattını kurar (`WAZUH_MINOR` değişkeni). Fork'un `main` dalı ise Wazuh 5.x geliştirme hattıdır; ayrıntı için `BRANCHING.md`.
