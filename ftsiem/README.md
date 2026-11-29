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
    obj/                  # FTSIEM-DEV-OBJ-01: SeaweedFS S3 (docker compose) + Object Lock testi
    app/                  # FTSIEM-DEV-APP-01: API + Portal (docker compose)
    agent/install-agent.sh     # FTSIEM-DEV-AGT-01: test endpoint
  services/
    api/                  # SIEM API (iskelet)
    portal/               # SIEM Portal (iskelet)
```

## Hızlı başlangıç (VMware üzerinde Ubuntu 24.04 sunucular)

Sunucu sayısı ve kaynaklar: [`docs/DEV_SERVERS.md`](docs/DEV_SERVERS.md).

### 1) Her sunucuda: repoyu al (SADECE `ftsiem/` klasörü iner, Wazuh kaynağı inmez)

Wazuh fork'u yaklaşık 0,5 GB'tır; sunuculara yalnızca bizim klasörü çekiyoruz. Aşağıdaki blok her VM'de **aynen** çalışır:

```bash
sudo apt-get update && sudo apt-get install -y git
cd ~
git clone --depth 1 --filter=blob:none --sparse --branch ftsiem/dev-bootstrap https://github.com/hmzsen/ftsiem.git ftsiem-repo
cd ftsiem-repo && git sparse-checkout set ftsiem
export FT=~/ftsiem-repo/ftsiem        # bundan sonraki komutlar bu değişkeni kullanır
ls $FT/deploy/dev                     # agent app bootstrap-common.sh db obj waz görünmeli
```

> Dal birleştirilince `--branch ftsiem/dev-bootstrap` yerine `--branch main` yazın. Sonradan güncellemek için: `cd ~/ftsiem-repo && git pull`.
> Oturumu kapatıp açtıysanız `export FT=~/ftsiem-repo/ftsiem` komutunu yeniden verin.

### 2) Her sunucuda: ortak hazırlık

```bash
sudo bash $FT/deploy/dev/bootstrap-common.sh
```

Docker grubu için oturumu kapatıp açın (veya komutları `sudo` ile çalıştırın).

### 3) Rolüne göre yalnızca birini çalıştır

| Sunucu | Komut |
|---|---|
| DB-01 | `cd $FT/deploy/dev/db && cp .env.example .env && nano .env && sudo docker compose up -d` |
| OBJ-01 | `cd $FT/deploy/dev/obj && cp .env.example .env && nano .env && sudo docker compose up -d` |
| WAZ-01 | `sudo bash $FT/deploy/dev/waz/install-wazuh-aio.sh` |
| APP-01 | `cd $FT/deploy/dev/app && cp .env.example .env && nano .env && sudo docker compose up -d --build` |
| AGT-01 | `sudo WAZUH_MANAGER=<WAZ-01 IP> bash $FT/deploy/dev/agent/install-agent.sh` |

Kurulum sırası: **DB → OBJ → WAZ → APP → AGT**. Ayrıntı ve doğrulama adımları `docs/DEV_SERVERS.md` içinde.

> `sudo` ile çalışırken `$FT` değişkeni sudo'ya aktarılmayabilir; bu yüzden `sudo bash $FT/...` yazımında değişken **sudo'dan önce** açılır ve sorun çıkmaz. `sudo -i` ile root kabuğuna geçtiyseniz `FT` değişkenini orada yeniden tanımlayın.

## Güvenlik notu (DEV)

-   `.env` dosyaları repoya girmez (`.gitignore`'da). Örnek değerler yalnızca `.env.example` içindedir ve **değiştirilmelidir**.
-   DEV ortamına gerçek müşteri/üretim logu alınmaz; yalnızca sentetik veri.
-   Bu betikler DEV içindir; PROD için ayrı hardening ve secret yönetimi (Vault) uygulanır.
-   Nesne depolama (SeaweedFS) için Object Lock desteği `deploy/dev/obj/test-object-lock.sh` ile **doğrulanmadan** kanıt arşivi için kullanılmamalıdır.
