# Wazuh Tabanlı SIEM - Yazılım Geliştirme Proje Planı

**Sürüm:** 1.0 (taslak)\
**Tarih:** 29 Kasım 2026\
**Bağlı doküman:** `wazuh_siem_topoloji_sunucu_gereksinimleri_v2.md` (altyapı ve kanıt mimarisi)\
**Kapsam:** İlk dağıtım tek kurum (single-tenant). Çok müşterili model 2. faz.

> **Not:** Süreler ve ekip büyüklüğü varsayımdır. Ekip kapasitesi ve öncelikler netleşince sprint takvimi yeniden hesaplanmalıdır. Hukuki maddeler (lisans, marka, 5651, KVKK) avukat görüşü olmadan kesinleşmez.

---

# 1. Hedef ve kapsam

## 1.1 Ürün hedefi

Wazuh'u çekirdekte az değiştirerek, üzerine kendi markalı arayüz, portal/API katmanı, alarm/rapor servisleri, güvenlik modülleri ve (kararlaştırılırsa) bağımsız bir kanıt (evidence) hattı ekleyen SIEM ürünü.

## 1.2 Geliştirilecek bileşenler

| # | Bileşen | Tür | Faz |
|---|---|---|---|
| 1 | Wazuh fork yönetimi (Manager/Agent/Indexer/Dashboard) | Fork + paketleme | 1 |
| 2 | Marka / tema (Dashboard) | Özelleştirme | 1 |
| 3 | Dashboard plugin'leri | Plugin (TypeScript/React) | 1-2 |
| 4 | SIEM API | Servis | 1-2 |
| 5 | SIEM Portal | Web uygulaması | 2 |
| 6 | Alert / Notification Service | Servis | 2 |
| 7 | Reporting Service | Servis | 2-3 |
| 8 | Security Modules (AD, FortiGate, VPN, VMware) | Decoder/rule paketleri | 1-3 (sürekli) |
| 9 | Evidence Service + TSA/Signing | Servis | 2-3 (5651 kararına bağlı) |
| 10 | CI/CD, SBOM, imzalama | Altyapı | 1 |
| 11 | Observability ve runbook'lar | Altyapı | 2-3 |

## 1.3 Kapsam dışı (ilk sürüm)

-   Çok müşterili (multi-tenant) model, müşteri bazlı faturalama
-   ESHS (yasal) zaman damgası modülü
-   SaaS bölgeleme ve otomatik provizyon
-   Mobil uygulama

---

# 2. Varsayımlar ve açık kararlar

| ID | Konu | Varsayım / durum |
|---|---|---|
| D-01 | 5651 rolü | **Açık.** Evidence modülü ayrı ve opsiyonel planlanır |
| D-02 | Wazuh marka kullanımı | **Açık.** Hukuki inceleme gerekir; arayüzde "Wazuh" ibaresi yönetimi ona göre |
| D-03 | Çekirdek fork derinliği | Varsayılan: çekirdeğe **dokunma**, yapılandırma/plugin/kural ile çöz. Fork yalnızca zorunluysa |
| D-04 | Teknoloji yığını | Öneri aşağıda (§3); ekip yetkinliğine göre değişebilir |
| D-05 | Container / Kubernetes | Docker Compose ile başla; Kubernetes ölçek ihtiyacı doğunca |
| D-06 | Ekip | Varsayım: 4-6 kişi (2 backend, 1 frontend/plugin, 1 güvenlik içerik/SOC, 1 DevOps, 0,5 ürün/test). Gerçek kadro netleşince plan güncellenir |
| D-07 | Wazuh sürümü | 4.14.x hattı; seçilen patch sürümü resmî sayfadan doğrulanıp sabitlenir. 5.0 beta kullanılmaz |

---

# 3. Teknik yaklaşım

## 3.1 Önerilen yığın

| Katman | Öneri | Gerekçe |
|---|---|---|
| Dashboard plugin | TypeScript + React (Wazuh/OpenSearch Dashboards plugin altyapısı), Yarn Classic | Wazuh Dashboard'ın zorunlu geliştirme yolu |
| SIEM API | TypeScript (NestJS) veya Go | Ekibin bildiği dil; OpenAPI ile sözleşme |
| SIEM Portal | React + TypeScript | Plugin ile bileşen paylaşımı |
| Alert / Reporting | Aynı dil + kuyruk (Redis/RabbitMQ) | Asenkron iş, yeniden deneme |
| Evidence / TSA | Go | Tek binary, güçlü kripto kütüphanesi, güvenli dağıtım |
| Veritabanı | PostgreSQL | Portal, kullanıcı, konfigürasyon |
| Kural / decoder | Wazuh XML + test fixture'ları | Resmî format |
| Test | Birim: framework testleri; entegrasyon: Docker Compose + Wazuh lab; yük: k6/özel log üretici | |
| CI/CD | GitHub Actions; Trivy, Gitleaks, Syft; imaj imzalama (cosign) | Altyapı dokümanı §14 |

## 3.2 Mimari ilkeler

1.  Wazuh API ve Indexer'a yalnızca SIEM API üzerinden erişilir.
2.  Her servis OpenAPI sözleşmesi ve sürümlenmiş şema ile konuşur.
3.  Evidence Service Wazuh'tan bağımsızdır; ham log kopyasını collector'dan alır.
4.  Konfigürasyon kod olarak tutulur (Git); elle sunucu değişikliği yok.
5.  Her bileşen için birim + entegrasyon testi, imaj taraması ve SBOM zorunlu.
6.  Gizli bilgi hiçbir zaman repo'da tutulmaz; Vault'tan okunur.

## 3.3 Repository yapısı (öneri)

``` text
siem-platform/
  wazuh-fork/            # yalnızca zorunlu yamalar; upstream ile senkron
  dashboard-fork/        # tema/marka ve çekirdek yamalar
  plugins/               # özel dashboard plugin'leri
  services/
    api/                 # SIEM API
    portal/              # SIEM Portal
    alert/               # Alert & Notification
    reporting/           # Reporting
    evidence/            # Evidence Service
    tsa/                 # TSA / Signing
  content/               # kural, decoder, entegrasyon paketleri + testleri
  deploy/                # Compose, Helm (ileride), Ansible
  tests/                 # entegrasyon, yük, güvenlik testleri
  docs/                  # ADR'ler, runbook'lar, API belgeleri
```

## 3.4 Upstream (Wazuh) senkron stratejisi

-   Fork'lar `upstream` remote'u ile izlenir; yalnızca belirlenmiş sürüm etiketlerine geçilir.
-   Özel yamalar küçük, ayrı ve belgelenmiş commit'ler olarak tutulur (yama listesi `docs/patches.md`).
-   Her Wazuh sürüm geçişi TEST'te upgrade testi ve uyumluluk kontrol listesinden geçer.

---

# 4. Yol haritası (fazlar)

Süreler ekip D-06 varsayımına göre tahminidir. 1 sprint = 2 hafta.

| Faz | Süre | Hedef | Çıkış kriteri |
|---|---|---|---|
| **F0 - Hazırlık** | 2-3 hafta | Kararlar, hukuki inceleme, ölçüm, ortam hazırlığı | D-01, D-02 kararı verildi; sürüm matrisi sabit; DEV hazır |
| **F1 - Temel** | 6 hafta (3 sprint) | Wazuh lab, CI/CD, ilk plugin, SIEM API iskeleti, Evidence prototipi | Uçtan uca "log gir → alarm → API'den oku" çalışıyor |
| **F2 - MVP** | 10-12 hafta (5-6 sprint) | Portal, Alert, kural paketleri, TEST ortamı, temel raporlar | UAT kabul edildi; TEST cluster testleri geçti |
| **F3 - Üretime hazırlık** | 8-10 hafta (4-5 sprint) | Evidence/TSA tam, raporlar, HA, güvenlik testleri, PROD kurulum | Kabul kriterleri (altyapı dokümanı §20) sağlandı |
| **F4 - Pilot** | 4-6 hafta | Kontrollü beta, gerçek veriyle ölçüm | Pilot geri bildirimi, SLA ölçümü |
| **F5 - 2. faz** | Sonra | Çok müşterili model, ESHS modülü, SaaS | Ayrı plan |

Toplam MVP'ye kadar yaklaşık **5-6 ay**, pilot dahil **7-8 ay** (tahmin).

---

# 5. Faz detayları ve sprint planı

## F0 - Hazırlık (2-3 hafta)

-   [ ] Avukat görüşü: Wazuh lisansları (GPLv2 / Indexer ve Dashboard lisansları), marka politikası, 5651 kapsamı, zaman damgası yaklaşımı, KVKK.
-   [ ] D-01 (5651 rolü) ve D-02 (marka) kararları.
-   [ ] Mevcut kaynaklardan 7-14 günlük log hacmi ve EPS ölçümü.
-   [ ] Sürüm matrisi (Wazuh 4.14.x patch, OS, bağımlılıklar) sabitleme.
-   [ ] GitHub Organization, repo yapısı, branch/PR kuralları, CODEOWNERS.
-   [ ] DEV ortamı kurulumu (altyapı dokümanı §6).
-   [ ] Ürün adı/markası ve tasarım dili taslağı.
-   [ ] Ekip rolleri ve çalışma düzeni (sprint, review, demo).

## F1 - Temel (3 sprint)

**Sprint 1 - Zemin**
-   Wazuh tek node lab (all-in-one), örnek agent'lar, sentetik log üreticisi.
-   Fork'ların çatallanması, upstream senkron kurulumu, derleme (build) hattı.
-   CI iskeleti: lint, test, SBOM, Trivy, Gitleaks.

**Sprint 2 - İlk değer**
-   Marka/tema: logo, renkler, başlıklar (Dashboard).
-   İlk özel plugin ("hello" sayfası → ilk gerçek ekran, ör. özet pano).
-   SIEM API iskeleti: kimlik doğrulama, Wazuh API proxy, sağlık uç noktası, OpenAPI.

**Sprint 3 - Uçtan uca**
-   SIEM API ↔ Wazuh API / Indexer entegrasyonu (alarm listesi, agent listesi).
-   PostgreSQL şeması (kullanıcı, rol, konfigürasyon) ve migrasyon aracı.
-   **Evidence prototipi:** segmentleme, hash zinciri, Merkle kökü, SoftHSM ile kendi TSA, OpenSSL ile doğrulama.
-   Faz çıkışı demosu.

## F2 - MVP (5-6 sprint)

| Sprint | Odak | Teslimatlar |
|---|---|---|
| 4 | Portal temeli | Giriş (MFA), rol modeli, ana sayfa, agent yönetimi ekranı |
| 5 | Alert servisi | Alarm yönlendirme (e-posta, webhook), eşik/kural bazlı bildirim, yeniden deneme |
| 6 | Güvenlik içerik 1 | Windows/AD kural paketi, FortiGate decoder'ları, testleri |
| 7 | TEST ortamı | Manager + 3 Indexer cluster, TEST VLAN, entegrasyon testleri |
| 8 | Raporlama v1 | PDF/CSV rapor, zamanlanmış rapor, şablonlar |
| 9 | UAT ve sertleştirme | Hata düzeltme, yük testi 1, dokümantasyon, demo |

Güvenlik içerik paketleri (AD, FortiGate, VPN, VMware, Linux auth) sprintlere paralel yürür; her pakette sentetik log fixture'ları ve beklenen alarm testleri bulunur.

## F3 - Üretime hazırlık (4-5 sprint)

| Sprint | Odak | Teslimatlar |
|---|---|---|
| 10 | Evidence Service v1 | Üretim kalitesinde segmentleme, imza, Object Storage entegrasyonu (Object Lock), manifest |
| 11 | TSA + dış çıpalar | HSM entegrasyonu, ≥ 2 dış TSA, kuyruk/yeniden deneme, doğrulama aracı, yeniden damgalama planı |
| 12 | HA ve dayanıklılık | Portal/API HA, PostgreSQL HA, node kaybı testleri, yedek/restore otomasyonu |
| 13 | Güvenlik | Pentest, tehdit modeli doğrulaması, bağımlılık ve imaj taramaları, hardening |
| 14 | Üretim kurulumu | PROD otomasyonu (Ansible), monitoring/alarm, runbook'lar, DR tatbikatı |

(5651 rolü "hayır" kararlanırsa sprint 10-11 küçülür veya F5'e kayar.)

## F4 - Pilot (4-6 hafta)

-   Kontrollü gerçek veri alımı; kapasite ve false-positive ölçümü.
-   Kural ayarlama, kullanıcı geri bildirimi, performans ince ayarı.
-   Pilot sonrası "go / no-go" toplantısı.

---

# 6. Epic ve kullanıcı hikâyesi listesi (başlangıç backlog'u)

| Epic | Örnek hikâyeler | Öncelik |
|---|---|---|
| E1 Platform ve CI/CD | Fork'lar derlenebilir; PR'da otomatik test/tarama; imajlar imzalı | P0 |
| E2 Marka ve arayüz | Dashboard temalı; ürün adı/logo uygulanmış | P1 |
| E3 SIEM API | JWT/OIDC kimlik doğrulama; rol bazlı yetki; alarm/agent uç noktaları; denetim kaydı | P0 |
| E4 Portal | Kullanıcı/rol yönetimi; agent envanteri; konfigürasyon ekranları | P0 |
| E5 Alert servisi | Kural bazlı bildirim; kanal yönetimi; teslim izleme | P0 |
| E6 Raporlama | Hazır rapor şablonları; zamanlama; dışa aktarma | P1 |
| E7 Güvenlik içerik | AD, FortiGate, VPN, VMware, Linux paketleri; MITRE ATT&CK eşlemesi | P0 |
| E8 Evidence / TSA | Hash zinciri; Merkle kök; kendi TSA; dış çıpa; doğrulama aracı | P1 (D-01'e bağlı) |
| E9 Gözlemlenebilirlik | Prometheus metrikleri, Grafana panoları, alarm kuralları | P1 |
| E10 Güvenlik ve uyumluluk | Tehdit modeli, pentest, KVKK kontrolleri, SBOM envanteri | P0 |
| E11 Operasyon | Runbook'lar, yedek/restore, upgrade/rollback prosedürü | P0 |
| E12 Dokümantasyon | Kurulum, yönetici, kullanıcı kılavuzu, API belgeleri | P1 |

Hikâye şablonu: **"<Rol> olarak <ihtiyaç> istiyorum, böylece <fayda>."** + kabul kriterleri + test notu.

---

# 7. Kalite, test ve güvenlik stratejisi

| Alan | Yaklaşım |
|---|---|
| Birim test | Her servis için kapsam hedefi (öneri ≥ %70, kritik modüllerde ≥ %85) |
| Entegrasyon | Docker Compose ile Wazuh lab + servisler; sentetik loglarla uçtan uca |
| Kural testi | Her kural/decoder için örnek log ve beklenen alarm; `wazuh-logtest` otomasyonu |
| Yük | Hedef EPS'nin 2-3 katı; node kaybı sırasında ölçüm |
| Güvenlik | SAST, bağımlılık ve imaj taraması, secret taraması, DAST, bağımsız pentest (F3) |
| Evidence | Kurcalama, saat sapması, anahtar rotasyonu, dış çıpa kesintisi testleri |
| Erişilebilirlik / UX | Temel kullanılabilirlik testi, tarayıcı uyumluluğu |
| Upgrade | Her Wazuh sürüm değişiminde TEST'te yükseltme + geri dönüş testi |

## Definition of Done (DoD)

1.  Kod review edilmiş, CI yeşil.
2.  Birim/entegrasyon testleri yazılmış ve geçiyor.
3.  Güvenlik taraması kritik/yüksek bulgu içermiyor.
4.  Dokümantasyon (API/ADR/runbook) güncel.
5.  TEST ortamında doğrulanmış.
6.  Metrik/log ve alarm gereksinimleri karşılanmış.

## Branch ve sürüm politikası

-   `main` korumalı; PR + en az 1 onay + zorunlu CI.
-   Conventional Commits; semantik sürümleme; her sürüm etiketi imzalı.
-   Hotfix dalı yalnızca kritik üretim hataları için.

---

# 8. Çalışma düzeni

-   2 haftalık sprintler; planlama, günlük kısa toplantı, sprint demosu, retrospektif.
-   Her sprint sonunda çalışır, demo edilebilir artım.
-   ADR (Architecture Decision Record) ile önemli kararların belgelenmesi.
-   Haftalık risk gözden geçirmesi (altyapı dokümanı §20.2 risk kaydı ile ortak).
-   Hukuki ve güvenlik maddeleri için faz çıkışında kontrol noktası.

---

# 9. Riskler (yazılım geliştirme)

| ID | Risk | Önlem |
|---|---|---|
| S-01 | Wazuh upstream değişiklikleri fork'u kırar | Küçük yama politikası, sürüm sabitleme, upgrade testi |
| S-02 | Dashboard plugin altyapısı sürümler arası değişir | Sürüm matrisi, plugin için entegrasyon testi |
| S-03 | Lisans/marka kısıtı arayüz kararlarını değiştirir | F0'da hukuki inceleme; marka katmanını ayrı tut |
| S-04 | Kapsam büyümesi (scope creep) | MVP tanımı sabit; değişiklik talepleri backlog'a |
| S-05 | Küçük ekipte bilgi tekeli | Kod review, ADR, runbook, çapraz eğitim |
| S-06 | Evidence modülü karmaşıklığı | Prototip önce; D-01 kararına kadar ayrı ve opsiyonel |
| S-07 | Kapasite tahmini yanlış | Erken ölçüm, yük testi, genişletilebilir tasarım |
| S-08 | Güvenlik açığı (SIEM'in kendisi) | Tehdit modeli, tarama, pentest, hızlı yama süreci |
| S-09 | Güvenlik içerik kalitesi (yanlış alarm yorgunluğu) | Fixture testleri, pilotta ayarlama, kural sahipliği |

---

# 10. Teslimatlar ve kilometre taşları

| Kilometre taşı | Hedef | Kanıt |
|---|---|---|
| M0 Kararlar tamam | F0 sonu | D-01, D-02, sürüm matrisi, DEV hazır |
| M1 Uçtan uca demo | F1 sonu | Log → alarm → API/arayüz; Evidence prototipi |
| M2 MVP / UAT | F2 sonu | Portal + Alert + kural paketleri + TEST cluster |
| M3 Üretime hazır | F3 sonu | Kabul kriterleri sağlandı; pentest kapandı; DR tatbikatı |
| M4 Pilot tamam | F4 sonu | Pilot raporu, go/no-go |

---

# 11. İlk 30 gün eylem listesi

1.  Avukat ile lisans/marka/5651/KVKK toplantısı planla.
2.  Log hacmi ve EPS ölçümüne başla (7-14 gün).
3.  D-01 ve D-02 için karar toplantısı.
4.  GitHub Organization ve repo iskeletini kur; CI taslağı.
5.  DEV VM'lerini ayağa kaldır; Wazuh tek node lab.
6.  Wazuh sürümünü resmî sayfadan doğrulayıp sabitle.
7.  Ürün adı ve görsel kimlik taslağı.
8.  Evidence prototipi için küçük bir "spike" (hash zinciri + Merkle + OpenSSL TSA).
9.  Ekip rolleri ve sprint takvimi netleştir.
10. Risk kaydını ve açık kararları haftalık gündeme al.

---

# Ek A. Sözlük (kısa)

| Terim | Açıklama |
|---|---|
| Fork | Bir açık kaynak projenin kendi kopyanızda değiştirilebilir hali |
| Upstream | Fork'un çatallandığı orijinal proje (Wazuh) |
| ADR | Mimari karar kaydı |
| SBOM | Yazılım bileşen envanteri |
| SAST / DAST | Kod / çalışan uygulama güvenlik taraması |
| DoD | Bir işin "bitti" sayılma ölçütleri |
| MVP | Değer üreten en küçük ürün sürümü |
| UAT | Kullanıcı kabul testi |
| EPS | Saniyedeki olay sayısı |
| Evidence | Ham logun değiştirilmeden imzalanıp saklandığı kanıt hattı |
