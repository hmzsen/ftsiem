# Branch ve Upstream Stratejisi

## Durum tespiti (29 Kasım 2026)

-   `hmzsen/ftsiem` = `wazuh/wazuh` fork'u. `main` dalı şu anda **Wazuh 5.1.0-alpha0** (geliştirme hattı).
-   Altyapı dokümanındaki karar: **kararlı 4.14.x hattı** kullanılır, 5.x PROD için kullanılmaz.
-   Sonuç: Ürünün Wazuh çekirdeği `main`'den değil, bir **4.14.x release etiketinden** üretilmelidir.

## Önerilen model

| Dal | Amaç |
|---|---|
| `main` | Upstream'i aynalar; **elle özel geliştirme yapılmaz** |
| `ftsiem/stable-4.14` | 4.14.x etiketinden türetilen ürün tabanı (özel yama burada) |
| `ftsiem/dev-*`, `feature/*` | Çalışma dalları; PR ile `ftsiem/stable-4.14` veya (şimdilik) `ftsiem/dev-bootstrap` |

Özel kodun hemen hepsi `/ftsiem` klasöründedir; bu sayede upstream birleştirmelerinde çakışma çıkmaz.
Wazuh kaynağına (örn. `src/`) yapılan her yama `ftsiem/docs/patches.md` içinde gerekçesiyle listelenir (henüz yama yok).

## Dashboard / Indexer

Wazuh Dashboard eklentileri (`wazuh-dashboard-plugins`) ve Indexer (`wazuh-indexer`) **ayrı Wazuh repolarıdır**; bu fork bunları içermez.
Bu bileşenler için ayrı fork'lar (`hmzsen/ftsiem-dashboard-plugins`, `hmzsen/ftsiem-indexer`) gerektiğinde açılır.
DEV'de resmî paketler kullanılır.

## Upstream senkronu (örnek)

```bash
git remote add upstream https://github.com/wazuh/wazuh.git   # bir kez
git fetch upstream --tags
git switch -c ftsiem/stable-4.14 v4.14.x                       # x = seçilen patch sürümü
```

Sürüm patch numarası, Wazuh resmî release sayfasından doğrulanıp `docs/VERSION_MATRIX.md` dosyasına yazılmalıdır.
