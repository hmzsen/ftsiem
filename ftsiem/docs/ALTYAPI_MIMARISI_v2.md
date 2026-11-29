# Wazuh Tabanlı Özel SIEM Platformu

## Topoloji, Sunucu İsimlendirme, DEV / TEST / PROD Altyapı Gereksinimleri ve Kanıt (Evidence) Mimarisi

**Doküman sürümü:** 2.0\
**Tarih:** 29 Kasım 2026\
**Durum:** Taslak - onaylı v1.0 üzerine revizyon\
**Ürün yaklaşımı:** Wazuh tabanlı, kendi markasıyla sunulan SIEM platformu (marka kararı: bkz. §17)\
**İlk dağıtım hedefi:** Tek kurum (single-tenant). SaaS / çok müşterili model 2. faz.\
**Hazırlayan notu:** Bu doküman teknik mimari önerisidir. Hukuki görüş değildir (bkz. §10 ve §20).

> **Güncelleme (29 Kasım 2026) - Nesne depolama kararı yeniden açıldı:** Bu dokümanda geçen "MinIO" ifadeleri taslak varsayımdı. MinIO resmî Docker Hub imajlarını kaldırmış; topluluk sürümünün geleceği ve tedarik zinciri belirsiz (bkz. [MinIO imaj değişikliği](https://www.minimus.io/post/minio-docker-image-changes-how-to-find-a-secure-minio-alternative); ikincil kaynak, doğrulanmalı). DEV'de SeaweedFS kullanılıyor. **PROD aday listesi:** SeaweedFS, Ceph RGW veya Object Lock'u doğrulanmış harici S3 cihazı. Her aday, `deploy/dev/obj/test-object-lock.sh` benzeri testle (retention süresi dolmadan silmenin reddedilmesi, yönetici hesabı dahil) **doğrulanmadan seçilmez**. Aşağıdaki "MinIO" geçen satırlar bu karar verilene kadar "S3 uyumlu object storage" olarak okunmalıdır. Açık karar §21'e eklenmiştir.

## Değişiklik özeti (v1.0 → v2.0)

| # | Değişiklik |
|---|---|
| 1 | Toplam kaynak hesapları düzeltildi (v1.0'da TEST disk, PROD RAM ve PROD disk toplamları hatalıydı). |
| 2 | EPS ve günlük log hacmi varsayımları tutarlı hale getirildi (§2.2). |
| 3 | Eksik bileşenler eklendi: Object Storage, Vault, iç CA, TSA/imza servisi, Manager load balancer, ikinci WAF. |
| 4 | Port tablosu düzeltildi (1516, 9300, 5601 eklendi); syslog hattı netleştirildi. |
| 5 | Topoloji diyagramı düzeltildi: ham arşiv, Indexer'dan değil ingestion noktasından alınır. |
| 6 | Yeni bölüm: Kanıt (Evidence) mimarisi ve **kendi altyapınızla zaman damgası** (§10). |
| 7 | Yeni bölümler: KVKK, tehdit modeli, lisans/marka riski, dağıtım teknolojisi kararı, maliyet kalemleri, risk kaydı, sözlük. |
| 8 | Kapsam tek kuruma indirildi; çok müşterili model 2. faza taşındı. |
| 9 | İsimlendirme standardı tek tipe indirildi (PORTAL/APP karışıklığı giderildi). |

---

# 1. Amaç ve kapsam

Bu doküman, Wazuh tabanlı özel SIEM ürününün geliştirme (DEV), test (TEST) ve üretim (PROD) ortamları için önerilen altyapı mimarisini tanımlar.

Kapsam:

-   Fiziksel / sanal altyapı topolojisi
-   Ağ segmentasyonu ve güvenlik bölgeleri
-   Sunucu isimlendirme standardı
-   Sunucu rolleri ve kaynak gereksinimleri
-   DEV, TEST ve PROD ortamları
-   Depolama, yedekleme ve felaket kurtarma
-   Kanıt (evidence) hattı, bütünlük ve zaman damgası
-   Güvenlik, erişim, sertifika ve secret yönetimi
-   GitHub, CI/CD ve imaj dağıtımı
-   KVKK, lisans ve marka riskleri
-   Kapasite planlama, maliyet ve büyüme
-   Kurulum ve devreye alma sırası

Bu dokümandaki boyutlandırma başlangıç referans kapasitesidir. Nihai PROD boyutlandırması; günlük log hacmi (GB/gün), EPS (saniyedeki olay), saklama süresi, arama yoğunluğu ve eşzamanlı kullanıcı sayısı ölçülerek kesinleştirilmelidir.

## 1.1 Tasarım ilkeleri

1.  Wazuh çekirdeğinde mümkün olduğunca az değişiklik yapılır; fork kontrollü ve gerekçeli olur.
2.  Marka, portal, özel modüller, raporlama ve entegrasyonlar ayrı bileşenlerde geliştirilir.
3.  DEV, TEST ve PROD ağ, kimlik bilgisi, veri ve erişim bakımından ayrılır.
4.  Wazuh Indexer arama/analiz katmanıdır; tek arşiv veya delil deposu kabul edilmez.
5.  **Analiz hattı (Wazuh) ile kanıt hattı (Evidence Path) birbirinden ayrıdır.** Kanıt hattı ham logu ayrıştırmadan, değiştirmeden saklar.
6.  PROD'a yalnızca test edilmiş, sürümlenmiş ve imzası doğrulanmış artefact aktarılır.
7.  Yönetim erişimi VPN + bastion + MFA ile yapılır.
8.  Tüm sistemlerde güvenilir zaman senkronizasyonu zorunludur (zaman damgasının temeli).
9.  Her ortamın ayrı secret, sertifika, DNS ve erişim politikası vardır.
10. Kapasite artışı ölçüm ve yük testi sonuçlarına göre yapılır.
11. SIEM'in kendisi de saldırı hedefidir; tehdit modeli §13'te tanımlıdır.

---

# 2. Mimari kararlar ve varsayımlar

## 2.1 Ürün bileşenleri

| Bileşen | Sorumluluk | Başlangıç yaklaşımı |
|---|---|---|
| Wazuh Manager | Agent iletişimi, decoder/rule analizi, alert üretimi | Resmî bileşen; kontrollü fork |
| Wazuh Agent | Endpoint telemetrisi ve log toplama | Resmî agent; gerekirse özel paketleme |
| Wazuh Indexer | Alert ve ilgili verilerin indekslenmesi | Resmî uyumlu sürüm |
| Wazuh Dashboard | Kullanıcı arayüzü | Marka/tema özelleştirmesi |
| Dashboard Plugin'leri | Özel sayfalar ve özellikler | Özel plugin |
| SIEM Portal | Kullanıcı, lisans ve genel yönetim | Özel uygulama |
| SIEM API | Portal ile Wazuh ve servisler arası kontrol katmanı | Özel servis |
| Alert / Notification Service | Alarm yönlendirme, e-posta, webhook | Özel servis |
| Reporting Service | PDF/CSV/XLSX ve zamanlanmış raporlar | Özel servis |
| Security Modules | AD, firewall, VPN, VMware algılama paketleri | Kural/entegrasyon deposu |
| **Evidence Service** (eski "Compliance Archive") | Ham log segmentleme, hash zinciri, imza, zaman damgası, saklama | Ayrı servis; Wazuh'tan bağımsız (§10) |
| **TSA / Signing Service** | Kendi RFC 3161 zaman damgası ve manifest imzalama | Ayrı servis + HSM/anahtar kasası |
| PostgreSQL | Portal, kullanıcı, konfigürasyon ve iş verisi | Özel uygulama veritabanı |
| Object Storage | Arşiv, rapor, yedek, artefact | S3 uyumlu, Object Lock destekli |
| Vault | Secret ve anahtar yönetimi | HashiCorp Vault veya OpenBao |
| İç CA (PKI) | İç TLS ve TSA sertifikaları | Offline root + online issuing CA |

**Sürüm uyumluluğu:** Manager, Indexer, Dashboard ve Plugin sürümleri sabit bir sürüm matrisiyle yönetilir; "latest" etiketi kullanılmaz. Agent sürümü Manager sürümünden yüksek olmamalıdır.

**Başlangıç sürüm kararı:** Kasım 2026 itibarıyla resmî sayfalarda en güncel kararlı hat **4.14.x** görünmektedir (en son 4.14.9, 14 Ekim 2026); Wazuh 5.0 beta aşamasındadır ve PROD için kullanılmaz. Bu bilgi kurulum öncesi resmî [release notes](https://documentation.wazuh.com/current/release-notes/) ve uyumluluk matrisinden doğrulanmalı, seçilen sürüm bu dokümana işlenmelidir. İşletim sistemi tek olarak sabitlenir (Ubuntu 24.04 LTS, Wazuh'un seçilen sürüm için desteklediği doğrulanarak); Indexer için ayrı "desteklenen Linux" ifadesi kullanılmaz.

## 2.2 Başlangıç kapasite varsayımı (tutarlı hale getirildi)

v1.0'daki "5-20 EPS/endpoint" ile "20-50 GB/gün" varsayımları birbiriyle çelişiyordu (5-20 EPS × 250-500 endpoint = 1.250-10.000 EPS ≈ 54-430 GB/gün). Aşağıdaki değerler tutarlıdır:

| Parametre | Varsayım |
|---|---|
| Endpoint sayısı | 250-500 |
| Ortalama EPS | 460-1.150 (≈ endpoint başına 1-3 EPS, sunucular + ağ cihazları dahil) |
| Peak EPS | Ortalamanın 3-5 katı (≈ 2.000-5.000) |
| Ortalama olay boyutu | ~500 bayt (ham) |
| Günlük ham log | 20-50 GB |
| Hot saklama | 30 gün (Indexer) |
| Arşiv saklama | Politikaya göre (varsayılan 1 yıl; bkz. §10.8) |
| Eşzamanlı kullanıcı | 5-15 |

Hesap: `GB/gün ≈ EPS × olay_boyutu × 86.400 / 10⁹`. 1.000 EPS × 500 B ≈ 43 GB/gün.

Bu değerler garanti değildir. **Yük testi ve en az 7-14 günlük gerçek ölçüm yapılmadan** performans taahhüdü verilmez. Wazuh'un resmî boyutlandırma tablosu ile çapraz doğrulama yapılmalıdır.

**Wazuh Manager cluster notu:** Cluster tek master + worker'lardan oluşur; master düştüğünde otomatik master seçimi yoktur, manuel müdahale/prosedür gerekir. Agent'lar iki Manager'a load balancer üzerinden bağlanmalıdır. Bu davranış runbook'a yazılır.

---

# 3. Genel topoloji

## 3.1 Mantıksal topoloji

İki ayrı hat vardır: **Analiz hattı** (Wazuh) ve **Kanıt hattı** (Evidence).

``` text
                      İNTERNET / KURUM KAYNAKLARI
                                |
                      [VPN / Güvenli Ingestion]
                                |
                   +------------+-------------+
                   |  EDGE / DMZ              |
                   |  Firewall / WAF / LB     |
                   +------------+-------------+
                                |
              +-----------------+------------------+
              |                                    |
       [Syslog Collector]  --(ham kopya)-->   [Evidence Service]
              |                                    |
   (Wazuh Agent ile okunur)                 [Hash zinciri + imza]
              |                                    |
     [Wazuh Manager Cluster]               [TSA / Signing Svc]
              |                                    |
     [Wazuh Indexer Cluster]            [Object Storage - Object Lock]
              |                                    |
   [SIEM API] - [Portal] - [Dashboard]     [Dış zaman çıpaları]
```

## 3.2 Fiziksel / sanal yerleşim

-   Sanallaştırma kümesi: en az 3 fiziksel host.
-   Indexer veri diskleri düşük gecikmeli SSD/NVMe.
-   Object Storage ayrı disk grubu/storage; yedek ayrı kimlik bilgileriyle korunur.
-   Üç Indexer node aynı fiziksel hostta çalıştırılmaz; anti-affinity kuralı uygulanır. Manager, PostgreSQL, TSA ve Vault da aynı arıza alanına yığılmaz.

## 3.3 Mermaid topoloji diyagramı

``` mermaid
flowchart TB
    subgraph Sources["Kurum Kaynakları"]
      WIN["Windows / AD"]
      LNX["Linux"]
      FW["FortiGate / Firewall"]
      VM["VMware / vCenter"]
      NET["Switch / Router / NAS"]
    end

    subgraph Edge["Edge / Ingestion"]
      VPN["Site-to-Site VPN / Secure Tunnel"]
      WAF["WAF / Reverse Proxy"]
      LB["Load Balancer (agent 1514)"]
      SYSLOG["Syslog Collector + Wazuh Agent"]
    end

    subgraph Apps["Uygulama Bölgesi"]
      PORTAL["SIEM Portal"]
      API["SIEM API"]
      DASH["Branded Wazuh Dashboard"]
      ALERT["Alert & Notification"]
      REPORT["Reporting"]
    end

    subgraph Wazuh["Analiz Hattı"]
      MGR["Wazuh Manager Cluster"]
      IDX["Indexer x3"]
    end

    subgraph Evidence["Kanıt Hattı"]
      EVD["Evidence Service"]
      TSA["TSA / Signing (HSM)"]
      OBJ["Object Storage (Object Lock)"]
      EXT["Dış Zaman Çıpaları"]
    end

    subgraph Data["Veri / Altyapı"]
      PG["PostgreSQL"]
      VAULT["Vault"]
      PKI["İç CA"]
      BKP["Backup Repository"]
    end

    WIN --> VPN
    LNX --> VPN
    FW --> VPN
    VM --> VPN
    NET --> SYSLOG
    VPN --> LB
    VPN --> SYSLOG
    LB --> MGR
    SYSLOG --> MGR
    SYSLOG -->|ham kopya| EVD
    MGR --> IDX
    WAF --> PORTAL
    WAF --> DASH
    PORTAL --> API
    DASH --> API
    API --> MGR
    API --> IDX
    API --> PG
    API --> ALERT
    API --> REPORT
    EVD --> TSA
    EVD --> OBJ
    TSA --> EXT
    TSA --> VAULT
    PKI --> TSA
    IDX -->|snapshot| OBJ
    PG --> BKP
    OBJ --> BKP
```

---

# 4. Ağ segmentasyonu

Aşağıdaki aralıklar örnektir; mevcut kurum IP planıyla çakışma kontrolü yapılmadan kullanılmaz.

| VLAN | Ad | Örnek subnet | Kullanım |
|---|---|---|---|
| 110 | MGMT | 10.110.10.0/24 | Hypervisor, iLO/iDRAC, yönetim |
| 120 | DEV | 10.110.20.0/24 | Geliştirme sunucuları |
| 130 | TEST | 10.110.30.0/24 | Test ve kabul |
| 140 | PROD-APP | 10.110.40.0/24 | Portal, API, servisler |
| 150 | PROD-SIEM | 10.110.50.0/24 | Wazuh Manager / Indexer |
| 160 | PROD-DATA | 10.110.60.0/24 | DB ve object storage |
| 170 | LOG-INGEST | 10.110.70.0/24 | Syslog / agent ingestion |
| 180 | BACKUP | 10.110.80.0/24 | Yedekleme trafiği |
| 190 | DMZ | 10.110.90.0/24 | WAF / reverse proxy |
| 200 | PROD-EVIDENCE | 10.110.100.0/24 | Evidence, TSA, Vault, PKI (en kısıtlı bölge) |

## 4.1 Güvenlik kuralları

-   İnternetten Manager, Indexer, PostgreSQL, Vault ve SSH erişimi açılmaz.
-   Portal ve Dashboard dış erişimi WAF / reverse proxy arkasındadır.
-   Wazuh API yalnızca SIEM API servisinden erişilebilir.
-   Indexer REST erişimi yalnızca yetkili backend ve yönetim ağındandır.
-   Syslog için TLS/TCP tercih edilir. UDP syslog kayıpsız teslimat garantisi vermez; kritik kaynaklarda TCP/TLS veya kuyruklayan collector kullanılır.
-   Yönetim erişimi VPN + MFA + bastion üzerindendir.
-   DEV/TEST ortamları PROD'a doğrudan erişemez.
-   PROD'dan DEV/TEST'e gerçek log kopyalanmaz.
-   Egress trafiği allow-list ile kısıtlanır. Evidence/TSA bölgesinden yalnızca onaylı dış TSA adreslerine çıkış açılır.
-   PROD-EVIDENCE bölgesine erişim ayrı yetki grubuyla ve oturum kaydıyla yapılır.

## 4.2 Önemli portlar

Portlar kullanılan Wazuh sürümüne ve konfigürasyona göre doğrulanmalıdır.

| Kaynak | Hedef | Port | Protokol | Amaç |
|---|---|---|---|---|
| Agent | Manager (LB üzerinden) | 1514 | TCP | Agent event iletişimi |
| Agent | Manager | 1515 | TCP | Agent enrollment |
| Manager ↔ Manager | Manager cluster | 1516 | TCP | Cluster iletişimi |
| Syslog kaynağı | Collector | 514 (veya 6514 TLS) | TCP/UDP | Syslog |
| Collector | Evidence Service | 443 / özel | TLS | Ham kopya aktarımı |
| SIEM API | Wazuh API | 55000 | HTTPS | Yönetim API |
| Manager | Indexer | 9200 | HTTPS | Alert indexing |
| Indexer ↔ Indexer | Indexer node'ları | 9300 | TCP/TLS | Cluster transport |
| Dashboard | Indexer | 9200 | HTTPS | Arama |
| Reverse proxy | Dashboard | 5601 | HTTPS | Dashboard (iç) |
| Kullanıcı | Reverse proxy | 443 | HTTPS | Portal ve dashboard |
| Uygulama | PostgreSQL | 5432 | TCP/TLS | Uygulama verisi |
| Uygulama | Object Storage | 443 | HTTPS | Arşiv ve dosya |
| Servisler | Vault | 8200 | HTTPS | Secret / anahtar |
| TSA | Dış TSA'lar | 443 / 80 | HTTPS/HTTP | RFC 3161 istekleri (allow-list) |
| Tüm node'lar | DNS / NTP | 53 / 123 | UDP/TCP | DNS / zaman |
| Yönetici | Bastion | 22 | SSH | Yalnızca yönetim ağı |

**Syslog tasarım kararı:** Syslog doğrudan Manager'a açılmaz. Collector VM'lerde rsyslog/syslog-ng logu alır, (a) yerel dosyaya yazar ve **collector üzerinde çalışan Wazuh Agent** bu dosyayı okuyarak Manager'a iletir, (b) aynı ham akışın kopyası Evidence Service'e gider. 514 portu yalnızca onaylı kaynak IP'lerine açılır.

---

# 5. Sunucu isimlendirme standardı

## 5.1 Format

``` text
<ORG>-<ENV>-<ROLE>-<NN>
```

Örnek: `FVT-DEV-APP-01`, `FVT-TST-WAZ-MGR-01`, `FVT-PRD-WAZ-IDX-02`

| Alan | Açıklama | Örnek |
|---|---|---|
| ORG | Organizasyon kısa adı | FVT |
| ENV | Ortam | DEV / TST / PRD |
| ROLE | Sunucu rolü | APP / API / WAZ-MGR |
| NN | İki haneli sıra | 01 / 02 / 03 |

## 5.2 Rol kısaltmaları (tek liste)

| Kısaltma | Anlam |
|---|---|
| BAST | Bastion / jump host |
| GIT | Git runner / build |
| REG | Container registry cache / artefact |
| WAF | WAF / reverse proxy |
| LB | Load balancer (agent / syslog) |
| APP | Portal / frontend (PORTAL kısaltması kullanılmaz) |
| API | SIEM API |
| WAZ-MGR | Wazuh Manager |
| WAZ-IDX | Wazuh Indexer |
| WAZ-DASH | Wazuh Dashboard |
| SYSLOG | Syslog collector |
| PG | PostgreSQL (DB kısaltması kullanılmaz) |
| ALERT | Alert / notification servisi |
| RPT | Reporting servisi |
| EVD | Evidence servisi |
| TSA | Zaman damgası / imza servisi |
| VAULT | Secret yönetimi |
| PKI | İç CA (issuing) |
| OBJ | Object storage node |
| MON | Monitoring |
| BKP | Backup proxy / server |

> v1.0'daki `DB`, `PORTAL`, `CMP`, `WAZ-01` gibi tutarsız isimler yukarıdaki listeye göre düzeltilmiştir (`DB`→`PG`, `PORTAL`→`APP`, `CMP`→`EVD`, `DEV-WAZ-01`→`DEV-WAZ-MGR-01`).

## 5.3 DNS isimleri

``` text
portal.siem.example.com
dashboard.siem.example.com
api.siem.example.com
```

Ortam bazında: `dev-portal.siem.internal`, `test-portal.siem.internal`, `portal.siem.example.com` (API için aynı kalıp).

Gerçek domain ve sertifika yönetimi ayrıca yapılır.

---

# 6. DEV ortamı

## 6.1 Amaç

-   Wazuh fork, dashboard plugin, API ve portal geliştirme
-   Güvenlik kuralı geliştirme
-   Evidence Service ve TSA prototipi (SoftHSM ile)
-   Unit test ve ilk entegrasyon testleri, Docker imaj üretimi

DEV ortamında gerçek veri kullanılmaz.

## 6.2 DEV sunucu listesi

| Hostname | Rol | vCPU | RAM | Disk | OS |
|---|---|---|---|---|---|
| FVT-DEV-BAST-01 | Bastion | 2 | 4 GB | 60 GB | Ubuntu 24.04 |
| FVT-DEV-GIT-01 | Self-hosted runner / build | 8 | 16 GB | 250 GB | Ubuntu 24.04 |
| FVT-DEV-APP-01 | Portal + API geliştirme | 8 | 16 GB | 200 GB | Ubuntu 24.04 |
| FVT-DEV-WAZ-MGR-01 | Tek node Wazuh lab (all-in-one) | 8 | 16 GB | 500 GB | Ubuntu 24.04 |
| FVT-DEV-PG-01 | PostgreSQL | 4 | 8 GB | 150 GB | Ubuntu 24.04 |
| FVT-DEV-MON-01 | Monitoring | 2 | 4 GB | 100 GB | Ubuntu 24.04 |
| FVT-DEV-OBJ-01 | MinIO tek node + TSA prototip | 2 | 4 GB | 200 GB | Ubuntu 24.04 |

**Toplam:** 34 vCPU, 68 GB RAM, 1.460 GB (~1,43 TB) sanal disk.

## 6.3 DEV yazılım bileşenleri

Git, Docker Engine + Compose, Node.js (`.nvmrc`'ye göre), Yarn Classic (Dashboard plugin), Python, CMake/GCC/G++/make, VS Code Remote SSH, PostgreSQL, Wazuh tek node lab, MinIO, SoftHSM + OpenSSL, GitHub Actions self-hosted runner (yalnızca izole), Trivy, Gitleaks, Syft.

## 6.4 DEV veri politikası

Sentetik Windows Security / Linux auth logları, test FortiGate syslog kayıtları, test AD domain'i, test VMware fixture verileri. Kişisel veri ve müşteri logu yoktur.

---

# 7. TEST / QA ortamı

## 7.1 Amaç

DEV sürümünün entegrasyon testi, agent uyumluluğu, kural doğruluğu / false-positive ölçümü, yük ve performans testi, güvenlik testi, upgrade/rollback, yedek geri yükleme, **evidence bütünlük ve zaman damgası doğrulama testleri** ve kullanıcı kabul testi (UAT). TEST mümkün olduğunca PROD'a benzer olmalı; gerçek veri kullanılmaz.

## 7.2 TEST sunucu listesi

| Hostname | Rol | vCPU | RAM | Disk | OS |
|---|---|---|---|---|---|
| FVT-TST-BAST-01 | Bastion | 2 | 4 GB | 60 GB | Ubuntu 24.04 |
| FVT-TST-APP-01 | Portal + API | 4 | 8 GB | 150 GB | Ubuntu 24.04 |
| FVT-TST-WAZ-MGR-01 | Wazuh Manager | 8 | 16 GB | 200 GB | Ubuntu 24.04 |
| FVT-TST-WAZ-IDX-01 | Indexer 01 | 8 | 32 GB | 500 GB | Ubuntu 24.04 |
| FVT-TST-WAZ-IDX-02 | Indexer 02 | 8 | 32 GB | 500 GB | Ubuntu 24.04 |
| FVT-TST-WAZ-IDX-03 | Indexer 03 | 8 | 32 GB | 500 GB | Ubuntu 24.04 |
| FVT-TST-WAZ-DASH-01 | Dashboard | 4 | 8 GB | 100 GB | Ubuntu 24.04 |
| FVT-TST-PG-01 | PostgreSQL | 4 | 8 GB | 200 GB | Ubuntu 24.04 |
| FVT-TST-ALERT-01 | Alert servisi | 2 | 4 GB | 80 GB | Ubuntu 24.04 |
| FVT-TST-RPT-01 | Reporting | 2 | 4 GB | 100 GB | Ubuntu 24.04 |
| FVT-TST-SYSLOG-01 | Syslog collector | 4 | 8 GB | 150 GB | Ubuntu 24.04 |
| FVT-TST-MON-01 | Monitoring | 2 | 4 GB | 100 GB | Ubuntu 24.04 |
| FVT-TST-OBJ-01 | MinIO (Object Lock testi) | 4 | 8 GB | 500 GB | Ubuntu 24.04 |
| FVT-TST-VAULT-01 | Vault | 2 | 4 GB | 60 GB | Ubuntu 24.04 |
| FVT-TST-TSA-01 | Evidence + TSA | 2 | 4 GB | 60 GB | Ubuntu 24.04 |

**Toplam:** 64 vCPU, 176 GB RAM, 3.260 GB (~3,18 TB) sanal disk.

(v1.0'da disk toplamı 2,14 TB yazılmıştı; doğru toplam, eklenen 3 sunucu hariç 2,64 TB'dır.)

TEST'teki üç Indexer cluster davranışını ve node kaybını test etmek içindir; PROD kapasitesini temsil etmez.

## 7.3 TEST senaryoları

| Test | Beklenen sonuç |
|---|---|
| Agent enrollment | Onaylı agent güvenli şekilde kaydolur |
| Agent disconnect | Bağlantı kaybı alarmı oluşur |
| AD brute force | Kural doğru alarm üretir |
| Privilege change | Yetki değişikliği kaydedilir |
| FortiGate VPN event | Kaynak ve kullanıcı ayrıştırılır |
| Syslog burst | Event kaybı ve kuyruk davranışı ölçülür |
| Indexer node loss | Cluster sağlığı ve veri erişimi doğrulanır |
| Manager master kaybı | Runbook ile worker'ın devralması doğrulanır |
| API authentication | Yetkisiz erişim reddedilir |
| Upgrade / rollback | Sürüm yükseltme ve geri dönüş doğrulanır |
| Backup restore | Yedekten geri dönüş doğrulanır |
| **Evidence bütünlük** | Segment hash zinciri ve imza doğrulaması başarılı |
| **Kurcalama testi** | Bir segmentte 1 bayt değiştirilince doğrulama başarısız olur |
| **Zaman damgası doğrulama** | Kendi TSA ve dış TSA token'ları bağımsız araçla (OpenSSL `ts -verify`) doğrulanır |
| **Saat sapması** | NTP kaynağı bozulunca alarm üretilir, damga reddedilir |
| **Anahtar rotasyonu** | Eski anahtarla atılan damgalar yeni anahtardan sonra da doğrulanır |
| Object Lock | Retention süresi dolmadan silme/üzerine yazma yönetici hesapla da reddedilir |

(Çok müşterili "tenant isolation" testi 2. fazdadır.)

---

# 8. PROD ortamı

## 8.1 Amaç ve profil

İlk kurumsal PROD ortamı için referans mimari: 250-500 endpoint, 20-50 GB/gün ham log, 3 node Indexer, 2 Manager, ayrı uygulama/veritabanı/evidence katmanı, ayrı yönetim ve ingestion ağı, yedekleme ve felaket kurtarma. Daha yüksek EPS/hacimde Manager ve Indexer kapasitesi artırılır.

## 8.2 PROD sunucu listesi

| Hostname | Rol | vCPU | RAM | Disk | Not |
|---|---|---|---|---|---|
| FVT-PRD-WAF-01 | WAF / reverse proxy | 4 | 8 GB | 100 GB | Aktif |
| FVT-PRD-WAF-02 | WAF / reverse proxy | 4 | 8 GB | 100 GB | HA (VRRP) |
| FVT-PRD-LB-01 | Load balancer (agent/syslog) | 2 | 4 GB | 60 GB | Agent 1514 dağıtımı |
| FVT-PRD-LB-02 | Load balancer | 2 | 4 GB | 60 GB | HA |
| FVT-PRD-APP-01 | SIEM Portal | 4 | 8 GB | 100 GB | Stateless |
| FVT-PRD-API-01 | SIEM API | 8 | 16 GB | 150 GB | |
| FVT-PRD-API-02 | SIEM API | 8 | 16 GB | 150 GB | HA |
| FVT-PRD-WAZ-MGR-01 | Wazuh Manager | 8 | 16 GB | 250 GB | Cluster master |
| FVT-PRD-WAZ-MGR-02 | Wazuh Manager | 8 | 16 GB | 250 GB | Cluster worker |
| FVT-PRD-WAZ-IDX-01 | Indexer 01 | 8 | 32 GB | 100 GB OS + 2 TB data | SSD/NVMe |
| FVT-PRD-WAZ-IDX-02 | Indexer 02 | 8 | 32 GB | 100 GB OS + 2 TB data | SSD/NVMe |
| FVT-PRD-WAZ-IDX-03 | Indexer 03 | 8 | 32 GB | 100 GB OS + 2 TB data | SSD/NVMe |
| FVT-PRD-WAZ-DASH-01 | Dashboard | 4 | 8 GB | 150 GB | |
| FVT-PRD-WAZ-DASH-02 | Dashboard | 4 | 8 GB | 150 GB | LB arkası |
| FVT-PRD-PG-01 | PostgreSQL primary | 4 | 16 GB | 500 GB | |
| FVT-PRD-PG-02 | PostgreSQL standby | 4 | 16 GB | 500 GB | HA / failover |
| FVT-PRD-ALERT-01 | Alert servisi | 4 | 8 GB | 100 GB | |
| FVT-PRD-RPT-01 | Reporting worker | 4 | 8 GB | 200 GB | |
| FVT-PRD-EVD-01 | Evidence Service | 4 | 8 GB | 150 GB | PROD-EVIDENCE VLAN |
| FVT-PRD-TSA-01 | TSA / Signing Service | 4 | 8 GB | 100 GB | HSM/YubiHSM bağlantılı |
| FVT-PRD-SYSLOG-01 | Syslog collector | 4 | 8 GB | 500 GB | Queue/buffer |
| FVT-PRD-SYSLOG-02 | Syslog collector | 4 | 8 GB | 500 GB | HA |
| FVT-PRD-VAULT-01 | Vault | 2 | 4 GB | 60 GB | Başlangıç tek node; HA için 3 node ve raft sonraki adım |
| FVT-PRD-PKI-01 | İç CA (issuing) | 2 | 4 GB | 60 GB | Root CA offline |
| FVT-PRD-OBJ-01..04 | MinIO (4 node, erasure coding) | 4 × 4 | 16 GB × 4 | 4 TB × 4 | Object Lock; harici S3 cihazı ile değiştirilebilir |
| FVT-PRD-MON-01 | Monitoring | 4 | 8 GB | 200 GB | SIEM'den bağımsız |
| FVT-PRD-BKP-01 | Backup proxy | 4 | 8 GB | 150 GB | Ayrı backup ağı |
| FVT-PRD-BAST-01 | Bastion | 2 | 4 GB | 60 GB | MFA |

**Toplam (31 VM):** 142 vCPU, 380 GB RAM, ~26,9 TB sanal disk (bunun 16 TB'ı object storage, 6,3 TB'ı Indexer).

> v1.0'da 102 vCPU / 260 GB RAM / 10,46 TB yazılıydı. O liste Object Storage, Vault, PKI, TSA, LB ve ikinci WAF içermiyordu ve toplamları hatalıydı (doğru RAM toplamı 268 GB, disk ≈ 10,0 TB).

Bu mimari tek başına sıfır kesinti garantisi vermez.

## 8.3 PROD fiziksel kaynak önerisi

| Kaynak | Başlangıç önerisi |
|---|---|
| Hypervisor | En az 3 fiziksel host (N+1) |
| CPU | Host başına 2 soket; Indexer vCPU'ları ayrılmış (overcommit yok), diğerleri en fazla 2:1 |
| RAM | Host başına 256-384 GB. N+1: bir host düştüğünde kalan ikisi 380 GB VM RAM'ini taşıyabilmeli (≥ 190 GB/host + hypervisor payı) |
| Boot | Enterprise SSD / RAID1 |
| Indexer datastore | SSD/NVMe |
| Arşiv | MinIO node'ları ayrı disk grubunda veya harici S3 uyumlu object storage |
| Network | 10 GbE; ingestion, storage ve yedek trafiği ayrı |
| Redundancy | Çift PSU, çift uplink, yedek switch yolu |
| Güç/ortam | UPS; sunucu odasında ortam izleme |

---

# 9. Depolama, log saklama ve yedekleme

## 9.1 Katmanlar

| Katman | İçerik | Teknoloji |
|---|---|---|
| Hot | Son ~30 günün sık sorgulanan eventleri | Indexer SSD/NVMe |
| Warm | Daha eski, seyrek sorgulanan indeksler (isteğe bağlı) | Ekonomik disk / lifecycle |
| Archive | Uzun süreli ham log ve kanıt arşivi | Object Storage + Object Lock |
| Backup | Konfigürasyon, DB, index snapshot, artefact | Ayrı backup repository |

## 9.2 Kapasite hesabı

`D` GB/gün ham log, `R` saklama günü, `C` sıkıştırma çarpanı (ham → sıkıştırılmış, ~0,15-0,25), `I` indeksleme çarpanı, `P` kopya sayısı (primary dahil).

``` text
Archive_GB = D × R × C
Indexer_GB = D × Hot_Gün × I × P
```

Wazuh varsayılanda yalnızca alarmları indeksler, tüm ham logu değil. Hesap, "arşiv loglarını" (archives) indeksleyip indekslemediğinize göre yapılmalıdır.

Örnek (en kötü durum; tüm olaylar indeksleniyor): 30 GB/gün, 30 gün, I = 1,5, 1 replica:

``` text
30 × 30 × 1,5 × 2 = 2.700 GB
```

50 GB/gün için: 4.500 GB. Üç node × 2 TB = 6 TB ham disk; %85 watermark ile kullanılabilir ≈ 5,1 TB. 50 GB/gün, her şeyi indeksleyen senaryoda **sınırdadır**; bu durumda node başına 3 TB önerilir.

Arşiv (1 yıl, 50 GB/gün, C = 0,2): `50 × 365 × 0,2 ≈ 3,6 TB` kullanılabilir. MinIO erasure coding (4 node, EC 2+2) ile ham disk ihtiyacı ≈ 7,3 TB; 4 × 4 TB = 16 TB tahsis büyüme ve 1,5 yıl saklama için pay bırakır.

## 9.3 Yedekleme

| Bileşen | Yöntem | Sıklık |
|---|---|---|
| PostgreSQL | Native backup / PITR | Sürekli WAL + günlük full |
| Wazuh config | Git + dosya yedeği | Her değişiklik + günlük |
| Rules / decoders | Git | Her commit |
| Dashboard config | Git / config yedeği | Her değişiklik |
| Indexer | Snapshot repository (Object Storage) | Günlük |
| Evidence arşivi | Replikasyon + ikinci Object Lock kopya | Sürekli / günlük |
| Vault / sertifikalar / TSA anahtar yedeği | Şifreli, parçalı (Shamir) yedek, offline | Kontrollü değişiklikte |
| VM | Uygulama tutarlı yedek | Günlük; DB native yedek yerine geçmez |

## 9.4 RPO / RTO hedefleri

| Servis | RPO | RTO |
|---|---|---|
| Portal / API | 15 dk | 2 saat |
| PostgreSQL | 5-15 dk | 1-2 saat |
| Wazuh Manager config | 15 dk | 2 saat |
| Indexer searchable data | Snapshot aralığına bağlı | 4-8 saat |
| Evidence arşivi | ≈ 0 (tasarıma göre) | 8-24 saat |

Bunlar hedeftir; test edilmiş SLA değildir.

## 9.5 Backup güvenliği

Backup ağı ayrı; backup yönetici hesabı günlük domain hesabından ayrı ve MFA'lı; Object Lock'lu kopya; en az bir off-site kopya; düzenli restore testi; silme yetkisi sınırlı. Fidye yazılımı senaryosu için backup kimlik bilgileri PROD yönetici hesaplarından tamamen ayrıdır.

---

# 10. Kanıt (Evidence) hattı, bütünlük ve zaman damgası

> **Önemli uyarı:** Bu bölüm teknik tasarımdır. Hangi kurumun/hizmetin 5651 kapsamında hangi yükümlülüğe tabi olduğu ve bir zaman damgasının hukuken geçerli sayılıp sayılmayacağı **avukat/uzman incelemesiyle** netleştirilmelidir. Bu bölümdeki "yasal geçerlilik" değerlendirmeleri kesin hukuki görüş değildir.

## 10.1 5651 rolü (açık karar)

Ürünün müşteri adına 5651 loglarını (hotspot, DHCP, NAT, firewall erişim kayıtları) arşivleyip arşivlemeyeceği **henüz kararlaştırılmamıştır**. Mimari bu nedenle Evidence Service'i Wazuh'tan bağımsız bir modül olarak tasarlar; sonradan açılıp kapatılabilir.

## 10.2 Neden "kendi sertifikamla imzalayayım" tek başına yetmez?

1.  **Zaman kanıtı üretmez.** İmzayı atan taraf saati ve anahtarı kontrol ediyorsa geçmişe dönük imza üretebilir. Zaman kanıtı, kayıt sahibinden **bağımsız** bir tarafa ihtiyaç duyar.
2.  **Yasal tanım dar olabilir.** 5070 sayılı Elektronik İmza Kanunu zaman damgasını, ESHS'nin (Elektronik Sertifika Hizmet Sağlayıcı) elektronik imzayla doğruladığı kayıt olarak tanımlar ([5070 sayılı Kanun](https://www.lexpera.com.tr/mevzuat/kanunlar/elektronik-imza-kanunu-5070)). Kendi CA'nızın damgası bu tanıma girmez.
3.  **5651 yönetmeliği metni doğrulanamadı.** Bir ikincil kaynak, ilgili toplu kullanım yönetmeliğinin günlük bütünlük değeri istediğini ve "zaman damgası" ifadesini açıkça içermediğini belirtiyor; piyasa pratiği ise KamuSM damgasıdır ([SSD Nodes rehberi](https://www.ssdnodes.com/learn/lang/tr/turkey-5651-wifi-logging-explained)). Bu bilgi ikincil kaynaktır; Resmî Gazete'deki güncel metin ve bir hukuk uzmanı görüşüyle doğrulanmalıdır.

**Sonuç:** Lisanssız yaklaşım teknik olarak güçlü bir bütünlük ve varlık kanıtı üretir, fakat 5070 anlamında ESHS zaman damgası **değildir**. Bu karar bilinçli bir risk olarak kabul edilir (§20, R-01).

## 10.3 Seçilen strateji: Kendi TSA + bağımsız dış çıpalar (ücretli ESHS damgası yok)

``` text
Ham log
  → [Evidence Service] segmentleme (örn. saatlik / N MB), kayıt başına hash zinciri
  → Segment SHA-256 + manifest (tenant, kaynak, zaman aralığı, kayıt sayısı, ilk/son zincir hash, önceki manifest hash)
  → Günlük Merkle ağacı (segment hash'lerinden) → günlük KÖK hash
  → [Katman 1] Kendi TSA: RFC 3161 token (HSM'deki anahtarla)
  → [Katman 2] Bağımsız dış çıpalar: ≥ 2 halka açık RFC 3161 TSA + isteğe bağlı OpenTimestamps
  → Object Storage (Object Lock / WORM): segmentler + manifestler + token'lar + sertifika zinciri
```

| Katman | Ne sağlar | Sınırı |
|---|---|---|
| 1. Kendi TSA (RFC 3161) | Standart formatta damga, görev ayrılığı (TSA anahtarı log yazan servisten ayrı), iç denetim | Bağımsız değil; anahtar sahibi geriye dönük üretebilir |
| 2. Dış çıpa (halka açık TSA ×2, OpenTimestamps) | Bağımsız taraftan "bu kök en geç bu tarihte vardı" kanıtı | ESHS damgası değil; sağlayıcı hizmet şartlarına bağlı |
| 3. ESHS (ücretli) | Yasal zaman damgası | **Bu sürümde yok**; mimari buna açık bırakılır (§10.7) |

Neden günlük kök hash? Her dosyaya ayrı damga yerine yalnızca günün kökünü damgalamak hem dış çağrı sayısını hem maliyeti düşürür; her segmentin Merkle ispatı (inclusion proof) ile kanıtlanabilmesini korur. Kritik kaynaklarda saatlik kök seçilebilir.

## 10.4 Kendi TSA tasarımı

-   **Yazılım:** RFC 3161 uyumlu TSA (OpenSSL `ts` ile başlangıç; üretimde Sigstore `timestamp-authority` gibi bakımlı bir TSA sunucusu değerlendirilir).
-   **Sertifika:** İç CA'dan, `id-kp-timeStamping` Extended Key Usage (critical) taşıyan ayrı TSA sertifikası. Sadece TSA işi için kullanılır, başka amaçla kullanılmaz.
-   **CA yapısı:** Offline root CA (donanımda, kasada) + online issuing CA. Root anahtarı hiçbir zaman ağa bağlanmaz.
-   **Anahtar koruması:** HSM (örn. YubiHSM 2 veya ağ HSM). DEV'de SoftHSM. Anahtar dışa aktarılamaz; kullanım denetim kaydına yazılır.
-   **Zaman kaynağı:** En az 3 bağımsız NTP kaynağı (kurumsal GPS/PTP NTP + 2 harici); sapma eşik değeri (örn. > 100 ms) aşılırsa TSA damga basmayı durdurur ve alarm üretir.
-   **Görev ayrılığı:** TSA yöneticisi ≠ Evidence/log yöneticisi ≠ depolama yöneticisi. İkili onay (four-eyes) ile anahtar işlemleri.
-   **Denetim:** Her damga isteği, seri numarası, hash ve zaman ayrı ve değiştirilemez günlüğe yazılır.

## 10.5 Dış çıpalar

-   En az iki bağımsız halka açık RFC 3161 sağlayıcı (örnek: DigiCert, Sectigo; FreeTSA gibi topluluk hizmetleri güvenilirlik/süreklilik açısından birincil olarak kullanılmaz). **Sağlayıcıların kullanım şartları ve oran sınırları dağıtımdan önce kontrol edilir.**
-   İsteğe bağlı: OpenTimestamps (Bitcoin çıpası). Onay gecikmesi saatler sürer; "sonradan güçlenen" kanıt olarak kullanılır.
-   Gönderilen yalnızca **kök hash**'tir (log içeriği veya kişisel veri dışarı çıkmaz).
-   Dış hizmet erişilemezse istek kuyruğa alınır, yeniden denenir; gecikme ve başarısızlık izlenir.

## 10.6 Doğrulama ve uzun süreli saklama

-   Her token ile birlikte TSA/CA sertifika zinciri, CRL/OCSP yanıtı saklanır (LTV).
-   Algoritma veya sertifika ömrü bitmeden **yeniden damgalama** (RFC 4998 ERS yaklaşımı): eski kanıt, yeni algoritma ve yeni damgayla sarılır.
-   Günlük **otomatik bütünlük doğrulaması** (rastgele örneklem + haftalık tam doğrulama) ve sonuç raporu.
-   Bağımsız doğrulayıcı araç: müşteriye/denetçiye, ürünümüze güvenmeden `openssl ts -verify` ile tekrarlanabilir doğrulama kılavuzu verilir.
-   Anahtar rotasyonu yılda en az bir kez (veya olay bazlı); eski TSA sertifikası doğrulama için saklanır.
-   **Anahtar ele geçirilirse:** Etkilenen dönemdeki Katman 1 damgaları güvenilmez sayılır; Katman 2 dış çıpalar o dönemin ispatı olarak kalır. Bu senaryo için runbook ve olay müdahale adımları yazılır.

## 10.7 ESHS damgasına geçiş seçeneği (sonraya hazırlık)

Mimari, günlük kök hash'i bir ESHS (örn. KamuSM) damga servisine göndermeye hazır olacak şekilde "damga sağlayıcı" arayüzüyle tasarlanır. Sonradan eklemek, yeniden tasarım değil, yeni bir sağlayıcı modülü ve sözleşme gerektirir. Müşteri veya denetçi ESHS damgası isterse bu modül devreye alınır.

## 10.8 Saklama süresi

Saklama süresi (hot ve arşiv) mevzuat ve sözleşmeye göre belirlenir; varsayılan 1 yıl alınmıştır ve **doğrulanmalıdır**. Süre dolunca silme işlemi de denetim kaydına yazılır.

## 10.9 Kontrol listesi

-   Ham logların kaynak, zaman ve collector bilgisiyle alınması
-   Güvenilir zaman senkronizasyonu ve sapma alarmı
-   Kayıt bazında hash zinciri, segment bazında hash ve manifest
-   Günlük Merkle kökü + kendi TSA + ≥ 2 dış çıpa
-   Anahtarların HSM'de, görev ayrılığı ve ikili onayla yönetimi
-   Object Lock / WORM ve retention lock
-   Silme/değiştirme girişimlerinin denetlenmesi
-   Düzenli otomatik doğrulama ve restore tatbikatı
-   Erişim ve export işlemlerinin audit trail kaydı
-   Yeniden damgalama planı

---

# 11. Kimlik, erişim, sertifika ve secret yönetimi

-   Yönetici erişimi VPN + MFA + bastion.
-   SSH anahtar tabanlı; root SSH ve parola girişi kapalı.
-   Servis hesapları kişisel hesaplardan ayrı; minimum yetki.
-   Wazuh API ve DB kimlik bilgileri Vault'ta; kısa ömürlü (dynamic) secret tercih edilir.
-   TLS sertifikaları iç CA ile merkezi yönetilir; yenileme ve süre sonu alarmı.
-   GitHub Actions secret'ları environment bazlı ayrı.
-   PROD deploy onay kapısı vardır.
-   Audit logları ayrı ve korumalı hedefe (Evidence hattı) aktarılır.
-   Kubernetes kullanılırsa Kubernetes Secret tek başına yeterli kabul edilmez; harici secret manager gerekir.
-   Vault unseal anahtarları Shamir ile parçalanır, farklı kişilerde tutulur.

---

# 12. Dağıtım teknolojisi kararı (VM / Container)

| Bileşen | Öneri |
|---|---|
| Wazuh Manager / Indexer / Dashboard | VM üzerinde paket kurulumu (resmî, desteklenen yol); container yalnızca DEV'de |
| Portal, API, Alert, Reporting, Evidence | Container (Docker Compose ile başla; ölçek gerektirirse Kubernetes) |
| PostgreSQL | VM (native) |
| Vault, PKI, TSA | VM (izole), HSM bağlantısı |

Kubernetes ilk fazda zorunlu değildir; operasyon yükü getirir. Karar §21'de açık maddedir.

---

# 13. Tehdit modeli (SIEM'e yönelik)

| Tehdit | Etki | Karşı önlem |
|---|---|---|
| Yönetici hesabının ele geçirilmesi | Kural silme, log silme | MFA, bastion, Object Lock, audit hattı ayrı |
| Log'un sonradan değiştirilmesi | Delil değeri kaybı | Hash zinciri, imza, dış çıpa, WORM |
| Log enjeksiyonu / sahte kaynak | Yanlış alarm, kanıt kirliliği | Agent kimlik doğrulama, kaynak IP allow-list, syslog TLS |
| TSA anahtarı çalınması | Sahte damga | HSM, ikili onay, dış çıpa, rotasyon |
| Saat manipülasyonu | Yanlış zaman damgası | Çoklu NTP, sapma alarmı, TSA durdurma |
| Fidye yazılımı | Veri/yedek şifreleme | Immutable yedek, ayrı kimlik bilgisi, offline kopya |
| Tedarik zinciri (bağımlılık, imaj) | Arka kapı | SBOM, imza, SHA pinleme, tarama |
| Dashboard/API zafiyeti | Yetkisiz erişim | WAF, güncel yama, pentest |
| İçeriden tehdit | Delil karartma | Görev ayrılığı, ikili onay, oturum kaydı |
| DoS / log seli | Kaybolan olay | Kuyruk, rate limit, kapasite payı |

---

# 14. GitHub ve CI/CD topolojisi

``` text
Developer Workstation
       |
       v
GitHub Organization
       |
       +--> Pull Request --> Lint / Unit Test / SAST --> Build / Integration Test
       |
       v
Protected Main / Release Tag
       |
       v
GitHub Actions
  +--> Container Build  +--> SBOM  +--> Vulnerability Scan  +--> Image Signing
       |
       v
Container Registry (GHCR veya özel registry)
       |
       v
TEST Deployment --> Acceptance / Load / Security Tests --> Manual Approval --> PROD Deployment
```

## 14.1 CI/CD güvenlik gereksinimleri

-   Workflow'larda minimum `permissions`.
-   Third-party action'lar tam commit SHA ile pinlenir.
-   Self-hosted runner PROD ağına erişmez.
-   Fork PR'larında secret kullanılmaz.
-   Artefact ve imaj sürümlenir; SBOM üretilir; zafiyet taraması yapılır.
-   İmajlar imzalanır, deploy öncesi imza doğrulanır.
-   PROD deploy protected environment ve manuel onayla yapılır.
-   Rollback için önceki imaj ve konfigürasyon korunur.
-   Air-gapped veya on-prem müşteri senaryosunda registry yansısı ve offline paket planı yapılır.

---

# 15. Monitoring ve operasyon

Monitoring sistemi SIEM'in kendisine bağımlı olmamalıdır (Prometheus + Grafana veya kurumsal çözüm).

**Wazuh:** cluster health, agent bağlı/kopuk sayısı, event queue/backlog, analysis throughput, decoder/rule hataları, API latency/hata oranı, indexing failures.

**Indexer:** cluster health, node durumu, heap, CPU/RAM, disk ve watermark, JVM GC, shard allocation, search/indexing latency, rejected requests.

**Uygulama:** API süresi, HTTP 4xx/5xx, queue depth, alarm teslim başarı oranı, rapor süresi, DB bağlantı havuzu, replikasyon gecikmesi, object storage erişilebilirliği.

**Evidence / TSA:** segment kapanış gecikmesi, günlük kök hash üretimi, kendi TSA ve dış çıpa başarı/gecikme, **NTP sapması**, doğrulama sonuçları, Object Lock durumu, sertifika/TSA sertifikası süre sonu.

**Altyapı:** CPU/RAM, disk gecikmesi/IOPS, dosya sistemi doluluğu, ağ throughput/drop, sertifika süre sonu, yedek başarısı, restore test durumu.

---

# 16. DEV / TEST / PROD karşılaştırması

| Özellik | DEV | TEST | PROD |
|---|---|---|---|
| Amaç | Geliştirme | QA / UAT / yük | Gerçek hizmet |
| Wazuh | Tek node lab | Manager + 3 Indexer | 2 Manager + 3 Indexer |
| Dashboard | Tek | 1 node | 2 node |
| Portal/API | Birleşik | Birleşik, ayrı servis | HA |
| PostgreSQL | Tek | Tek | Primary + standby |
| Object Storage | MinIO tek node | MinIO tek node | MinIO 4 node + Object Lock |
| TSA / HSM | SoftHSM | Test CA + SoftHSM | HSM + iç CA + dış çıpalar |
| Veri | Sentetik | Sentetik / anonim | Gerçek |
| Network | İzole DEV VLAN | İzole TEST VLAN | Ayrı PROD VLAN'lar |
| CI/CD | Build/test | Otomatik deploy | Onaylı release |
| Backup | Günlük | Günlük | PITR + immutable |
| HA | Gerekmez | Test edilir | Kritik servislerde |
| Kaynak | 34 vCPU / 68 GB | 64 vCPU / 176 GB | 142 vCPU / 380 GB |

---

# 17. Lisans, marka ve KVKK

## 17.1 Lisans ve marka (doğrulanması gereken)

-   Wazuh çekirdek bileşenleri (Manager/Agent) GPLv2 lisanslıdır; Indexer/Dashboard bileşenleri OpenSearch kaynaklıdır ve farklı lisanslar (Apache 2.0 vb.) içerir. **Bu madde kesin hukuki değerlendirme değildir; her bileşenin lisansı resmî depolardan ve bir avukatla doğrulanmalıdır.**
-   Ürünü müşteri sitesine kurulum (on-premise) olarak dağıtmak, GPL kaynak kodu sunma yükümlülüğünü doğurabilir. SaaS'ta durum farklıdır; yine de hukuki görüş alınmalıdır.
-   "Kendi markasıyla sunma": Wazuh adı, logosu ve markası için ticari marka politikası kontrol edilmeli; marka ve isimler değiştirilirken izin verilen sınırlar ve gerekli atıf/bildirimler netleştirilmelidir. (Bu tur için Wazuh ticari marka politikası doğrulanmadı.)
-   Üçüncü taraf bileşen lisans envanteri (SBOM üzerinden) tutulur.

## 17.2 KVKK

-   Loglar IP adresi, kullanıcı adı, cihaz ve davranış verisi içerir; çoğu durumda kişisel veridir.
-   Veri sorumlusu/işleyen rolleri netleştirilir; aydınlatma metni, saklama-imha politikası ve VERBİS kayıtları gözden geçirilir.
-   Erişim, export ve silme işlemleri kayıt altına alınır; maskeleme/pseudonymization seçenekleri değerlendirilir.
-   Veri lokasyonu ve yurt dışına aktarım (dış TSA'ya yalnızca hash gittiği için kişisel veri çıkmaz; yine de teyit edilir) belgelenir.
-   Güvenlik ihlali bildirim süreci hazırlanır.

---

# 18. Maliyet kalemleri (tahmini bütçe için başlık listesi)

Tutarlar ölçüm ve tedarik teklifleriyle doldurulacaktır.

| Kalem | Not |
|---|---|
| Fiziksel host (3+) ve storage | N+1, SSD/NVMe, 10 GbE |
| Object storage (MinIO node'ları veya harici cihaz) | 16 TB başlangıç |
| HSM (YubiHSM 2 veya ağ HSM) | TSA anahtarı için |
| Yedek ortamı + off-site | Ayrı ağ, Object Lock |
| İşletim sistemi/hypervisor lisansları | ESXi vb. |
| Vault (açık kaynak OpenBao veya ticari) | |
| Monitoring | Açık kaynak |
| Dış TSA kullanımı | Ücretsiz sağlayıcılarda 0; ticari plan gerekirse ücret |
| ESHS zaman damgası | **Şimdilik kapsam dışı**; eklenirse yıllık küçük kalem |
| Hukuki danışmanlık | Lisans, marka, 5651, KVKK |
| Pentest ve bağımsız güvenlik denetimi | PROD öncesi |
| Alan adı, harici sertifika | |
| İşçilik | Geliştirme, SOC/işletim |

---

# 19. Kurulum ve devreye alma sırası

## Faz 0 - Tasarım onayı
-   [ ] Gerçek günlük log hacmini ve EPS'i en az 7-14 gün ölç.
-   [ ] Endpoint sayısını netleştir.
-   [ ] Saklama süresi ve arşiv politikasını belirle.
-   [ ] VLAN / subnet planını mevcut ağla karşılaştır.
-   [ ] Wazuh bileşen sürüm matrisini sabitle (4.14.x hattı; resmî sayfadan doğrula).
-   [ ] **Avukat görüşü:** Wazuh lisans/marka, 5651 kapsamı ve zaman damgası yaklaşımı, KVKK.
-   [ ] 5651 rolü kararı (§10.1).
-   [ ] HSM seçimi ve dış TSA sağlayıcı şartları incelemesi.

## Faz 1 - DEV
-   [ ] GitHub Organization ve Wazuh/Dashboard fork'ları.
-   [ ] DEV VM'leri, Docker ve build araçları.
-   [ ] Wazuh tek node lab.
-   [ ] İlk özel dashboard plugin.
-   [ ] CI workflow (SBOM, tarama, imzalama).
-   [ ] **Evidence prototipi:** segmentleme + hash zinciri + Merkle kökü + SoftHSM ile kendi TSA + OpenSSL doğrulama.

## Faz 2 - TEST
-   [ ] TEST VLAN ve firewall kuralları.
-   [ ] Manager ve 3 Indexer cluster.
-   [ ] Agent test domain'i, FortiGate syslog testleri.
-   [ ] Kural/decoder testleri, yük testi.
-   [ ] Upgrade / rollback, backup restore.
-   [ ] **Evidence testleri:** kurcalama, NTP sapması, anahtar rotasyonu, dış çıpa gecikmesi, Object Lock.
-   [ ] Pentest ön hazırlık.

## Faz 3 - PROD
-   [ ] Fiziksel host N+1 kapasite doğrulaması.
-   [ ] SSD/NVMe datastore ve object storage.
-   [ ] Offline root CA töreni, issuing CA, HSM kurulumu ve TSA anahtar töreni (tutanaklı).
-   [ ] Firewall / WAF / LB.
-   [ ] Manager cluster, 3 Indexer.
-   [ ] Dashboard ve portal HA, PostgreSQL HA.
-   [ ] Object Lock / immutable arşiv.
-   [ ] Monitoring ve alarm.
-   [ ] Güvenlik hardening, pentest, DR tatbikatı.
-   [ ] Kontrollü beta yayın.

---

# 20. Üretim öncesi kabul kriterleri ve risk kaydı

## 20.1 Kabul kriterleri

1.  Tüm bileşenler desteklenen ve test edilmiş sürüm matrisinde.
2.  Manager ve Indexer node kaybı senaryoları test edilmiş.
3.  Agent bağlantı kopması ve yeniden bağlanması doğrulanmış.
4.  Kritik kurallar test edilmiş, false-positive oranı ölçülmüş.
5.  API ve portal yetkilendirmesi test edilmiş.
6.  TLS ve secret yönetimi tamamlanmış.
7.  Backup restore başarılı.
8.  Evidence bütünlük, kurcalama ve zaman damgası doğrulama testleri başarılı.
9.  Object Lock retention testi yönetici hesapla dahi atlatılamadı.
10. Dış çıpa kesintisi, NTP sapması ve anahtar rotasyonu senaryoları test edilmiş.
11. SIEM alarmı ve bildirim akışı doğrulanmış.
12. Yük testi hedef EPS ve log hacmini karşılamış.
13. Monitoring ve runbook'lar hazır; rollback planı belgelenmiş.
14. Lisans bildirimleri ve kaynak kodu yükümlülükleri hukuk tarafından kontrol edilmiş.
15. 5651 / KVKK / zaman damgası yaklaşımı uzman incelemesinden geçmiş.
16. Bağımsız güvenlik testi (pentest) bulguları kapatılmış.

## 20.2 Risk kaydı

| ID | Risk | Olasılık | Etki | Önlem / Sahip |
|---|---|---|---|---|
| R-01 | Kendi TSA + dış çıpa yasal ESHS damgası sayılmaz; 5651 denetiminde yetersiz bulunabilir | Orta | Yüksek | Avukat görüşü; ESHS modülü hazır (§10.7); müşteriye açık bilgilendirme |
| R-02 | Wazuh lisans/marka ihlali | Orta | Yüksek | Hukuki inceleme, marka ayrımı, atıflar |
| R-03 | Kapasite yetersizliği (EPS/GB tahmini hatalı) | Orta | Orta | 7-14 gün ölçüm, yük testi, genişletilebilir tasarım |
| R-04 | TSA anahtarı ele geçirilmesi | Düşük | Yüksek | HSM, ikili onay, dış çıpa, rotasyon |
| R-05 | NTP/saat sapması | Orta | Yüksek | Çoklu NTP, sapma alarmı, damga durdurma |
| R-06 | Tek fiziksel host arızası | Orta | Yüksek | Anti-affinity, N+1 |
| R-07 | Wazuh Manager master arızası | Orta | Orta | Runbook, otomatik kontrol, LB |
| R-08 | Kişisel veri ihlali (KVKK) | Düşük | Yüksek | Erişim kontrolü, maskeleme, bildirim süreci |
| R-09 | Sürüm uyumsuzluğu / plugin kırılması | Orta | Orta | Sürüm matrisi, TEST'te upgrade testi |
| R-10 | Dış TSA sağlayıcı kesintisi/şart değişikliği | Orta | Düşük | ≥ 2 sağlayıcı, kuyruk, izleme |
| R-11 | Yedek ve arşivin aynı kimlik bilgisine bağlı olması | Düşük | Yüksek | Ayrı yetki, off-site, Object Lock |
| R-12 | Operasyon yükü (küçük ekip) | Yüksek | Orta | Otomasyon, sade mimari, aşamalı büyüme |

---

# 21. Açık kararlar ve gereken ölçümler

| Karar / veri | Neden gerekli? | Durum |
|---|---|---|
| 5651 kapsamı ve ürünün rolü | Evidence hattının zorunlu olup olmadığı | **Açık** |
| ESHS damgası ihtiyacı | Yasal geçerlilik | Şimdilik kapsam dışı; avukata sorulacak |
| Endpoint sayısı (ilk yıl) | Manager/Indexer kapasitesi | Açık |
| Günlük ham log GB ve ortalama/peak EPS | Disk, arşiv ve ingestion | Ölçülecek |
| Hot ve arşiv saklama süresi | Indexer ve object storage | Açık |
| Eşzamanlı kullanıcı | Dashboard/API kapasitesi | Açık |
| RPO / RTO | HA ve DR | Taslak hedef var |
| Mevcut ESXi host kaynakları ve storage IOPS | Yerleşim ve N+1 | Açık |
| SaaS lokasyonu / veri bölgesi | Veri egemenliği | 2. faz |
| Çok müşterili model (cluster / paylaşımlı) | Maliyet ve izolasyon | 2. faz |
| Container / Kubernetes kararı | Operasyon yükü | Açık |
| HSM modeli | Anahtar güvenliği ve bütçe | Açık |
| Nesne depolama ürünü (MinIO yerine) | Object Lock/WORM güvencesi, destek, lisans | **Açık**; aday: SeaweedFS, Ceph RGW, harici S3 cihazı; Object Lock testi şart |
| Marka stratejisi | Lisans/marka riski | Açık |

## Kesinleştirme için gereken ölçümler

-   En az 7-14 günlük gerçek log hacmi ve EPS ölçümü.
-   24 saatlik disk büyümesi.
-   Indexer heap ve disk kullanım testi.
-   Agent başına CPU/RAM etkisi.
-   Arama ve rapor sorgu performansı.
-   Arşiv sıkıştırma oranı ve restore süresi.
-   Evidence segment kapanış, hash ve doğrulama süreleri.

---

# 22. Sonuç ve önerilen başlangıç

1.  Önce DEV ortamını kur ve Wazuh'u çalıştır.
2.  Evidence prototipini (hash zinciri + Merkle + kendi TSA + dış çıpa) küçük ölçekte DEV'de kanıtla.
3.  İlk özel Dashboard plugin'ini geliştir ve Wazuh API üzerinden SIEM API katmanını kur.
4.  TEST'te 3 Indexer + Manager cluster ve evidence testlerini doğrula.
5.  Faz 0'daki hukuki incelemeleri (lisans, marka, 5651, KVKK, zaman damgası) PROD'dan önce tamamla.
6.  PROD için en az 3 fiziksel host, ayrı SSD/NVMe Indexer depolaması ve bağımsız immutable arşiv tasarla; kaynakları gerçek ölçümle son kez boyutlandır.

**Önemli kapasite uyarısı:** PROD tablosu başlangıç referansıdır. 20-50 GB/gün ve 250-500 endpoint hedefi için gerçek kapasite Wazuh benchmark'ı ve Indexer testleriyle onaylanmalıdır. Indexer disk değerleri node başınadır; kullanılabilir alan replica, watermark ve boş alan payı nedeniyle daha düşüktür.

**Önerilen ilk teknik aksiyon:** Mevcut ESXi kümesinde DEV'i kur; TEST'i ayrı VLAN ve datastore'da kur; PROD kaynaklarını ölçüm ve HA testleri bittikten sonra tahsis et.

---

# Ek A. Sözlük

| Terim | Açıklama |
|---|---|
| 5651 | İnternet ortamı yayınlarını ve erişim sağlayıcılarının log tutma yükümlülüklerini düzenleyen kanun |
| 5070 | Elektronik İmza Kanunu |
| Hash (SHA-256) | Verinin "parmak izi"; küçük değişiklik tamamen farklı hash üretir |
| Hash zinciri | Her kaydın hash'ine önceki kaydın hash'inin katıldığı yapı |
| Merkle ağacı | Çok sayıda hash'i tek "kök" hash'te toplayan ağaç; her parça için ispat çıkarılabilir |
| Zaman damgası | "Bu veri en geç şu anda vardı" diyen, güvenilir tarafça imzalanmış kayıt |
| TSA | Time Stamping Authority; zaman damgası veren sunucu/kurum |
| RFC 3161 | Zaman damgası isteme/verme için standart protokol ve format |
| RFC 4998 (ERS) | Uzun süreli kanıt saklama ve yeniden damgalama standardı |
| ESHS | Elektronik Sertifika Hizmet Sağlayıcı; BTK'ya bildirilmiş yasal e-imza/zaman damgası sağlayıcısı |
| KamuSM | TÜBİTAK BİLGEM'in ESHS'si |
| CA / PKI | Sertifika otoritesi / sertifika altyapısı |
| HSM | Anahtarın içinden çıkarılamadığı donanım güvenlik modülü |
| OpenTimestamps | Kök hash'i Bitcoin ağına çıpalayan ücretsiz zaman damgası hizmeti |
| Object Lock / WORM | Süre dolana kadar silinemeyen/değiştirilemeyen depolama modu |
| Evidence Path | Ham logun değiştirilmeden, imzalanıp saklandığı kanıt hattı |
| Tenant | SIEM'i kullanan müşteri/kurum (2. fazda çoklu) |
| Cluster | Birlikte çalışan sunucu grubu |
| EPS | Saniyedeki olay sayısı |
| KVKK | Kişisel Verilerin Korunması Kanunu |
| RPO / RTO | Kabul edilebilir veri kaybı süresi / geri dönüş süresi |
| LTV | Long-Term Validation; imzanın uzun yıllar sonra da doğrulanabilmesi |
| N+1 | Bir parçanın arızasında bile yük taşıyabilecek yedek kapasite |

# Ek B. Kaynaklar

-   [Wazuh release notes](https://documentation.wazuh.com/current/release-notes/)
-   [5070 sayılı Elektronik İmza Kanunu (Lexpera)](https://www.lexpera.com.tr/mevzuat/kanunlar/elektronik-imza-kanunu-5070)
-   [5651 loglama özeti (SSD Nodes, ikincil kaynak)](https://www.ssdnodes.com/learn/lang/tr/turkey-5651-wifi-logging-explained)
