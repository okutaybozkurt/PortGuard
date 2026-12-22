# PortGuard

🇬🇧 [English](README.md) · 🇹🇷 **Türkçe**

> **macOS MenuBar Port & Resource Monitor** — Geliştirici portlarını (Node, Python, Docker, Go, Flutter vb.) anlık izleyen, RAM/CPU kullanımını gösteren ve tek tıkla süreç sonlandıran ultra hafif macOS uygulaması.

![macOS 13+](https://img.shields.io/badge/platform-macOS%2013.0%2B-blue?logo=apple)
![Swift 5.9](https://img.shields.io/badge/Swift-5.9-orange?logo=swift)
![SwiftUI](https://img.shields.io/badge/UI-SwiftUI-purple)
![License MIT](https://img.shields.io/badge/license-MIT-green)

---

## Problem ve Çözüm

### Problem
Yazılım geliştiriciler gün içerisinde `npm run dev`, `flutter run`, `vite`, `docker`, `python uvicorn` gibi birçok geliştirme sunucusu çalıştırır. Terminal sekmeleri kapatıldığında arka planda açık unutulan bu portlar:
- Ciddi oranda **RAM (1 - 4 GB+)** ve **CPU (%15 - %30+)** tüketir.
- Mac cihazlarda **pil ömrünü hızlıca tüketir** ve cihazın ısınmasına neden olur.
- Yeni bir proje başlatıldığında `EADDRINUSE: address already in use` port çakışması hatasına yol açar.

### Çözüm: PortGuard
PortGuard; macOS sistem çubuğunda (MenuBar) ve ana pencerede (Dashboard) çalışan, arka planda geliştirici portlarını tarayarak hangi servisin hangi portu kullandığını, ne kadar RAM/CPU tükettiğini gösteren ve tek tıkla ilgili süreci güvenle sonlandırmaya (`kill -15`) yarayan hafif ve şık bir uygulamadır.

---

## Öne Çıkan Özellikler

- **Anlık Port ve PID Tespiti:** `/usr/sbin/lsof` ve `/bin/ps` entegrasyonu ile dinlenen tüm TCP portlarını milisaniyeler içinde listeler.
- **Port Çakışma Çözücü:** Meşgul portta tek tıkla "Durdur ve Yeniden Başlat". Komut ve dizin onay penceresinde gösterilir; argümanlar shell'de yeniden yorumlanmaz, kill öncesi süreç yeniden doğrulanır.
- **Hızlı Arama Paleti (`⌥⌘P`):** Her yerden açılan Spotlight benzeri palet; port veya süreç adıyla ara, ikinci onayla durdur, `⌘↩` ile yeniden başlat.
- **Süreç Detayı:** Çalışma dizini, tam komut satırı, PID/PPID ve başlangıç zamanı.
- **Düşük Kaynak Tüketimi:** Pencere veya popover görünür değilken yenileme seyrekleşir, ağ taraması atlanır.
- **Canlı RAM & CPU Takibi:** Süreç bazlı gerçek zamanlı RAM (MB/GB) ve CPU (%CPU) kullanımını gösterir.
- **Ağ Aktivitesi (Network Activity):** Sistemdeki aktif TCP (ESTABLISHED) bağlantılarını süreç bazında izler.
- **Geçmiş & Trend Takibi (History):** Günlük RAM/CPU pikleri ve aktif port sayılarını son 14 gün için yerel JSON dosyalarında saklar.
- **Otomatik Kural & Politika Motoru (Rule Engine):** Belirli RAM veya CPU sınırlarını aşan süreçler için otomatik uyarı veya sonlandırma (kill) kuralları tanımlama imkânı.
- **Proje Port Tarayıcısı (Project Scanner):** Seçtiğiniz proje klasöründeki konfigürasyon dosyalarını (`package.json`, `.env`, `docker-compose.yml` vb.) tarayarak kullanılan portları ve olası çakışmaları tespit eder.
- **Tek Tıkla veya Toplu Süreç Sonlandırma:** Çakışan veya fazla kaynak tüketen servisleri güvenle sonlandırır (`kill -15`). Birden fazla port seçilerek tek seferde (Batch Kill) durdurulabilir.
- **Dinamik Dil Desteği:** Ayarlar üzerinden uygulamayı yeniden başlatmadan anında Türkçe veya İngilizce arayüze geçiş yapabilirsiniz.
- **Güncelleme Bildirimi:** İsteğe bağlı. Yeni sürüm çıkınca sürüm notunu gösteren küçük bir rozet belirir.
- **Girişte Başlat:** İsteğe bağlı. Pencere açmadan menü çubuğunda başlar.
- **Proje Adı:** Sürecin hangi projeye ait olduğunu gösterir (`node · my-shop`); ad, çalışma klasörünün yolundan bulunur. Claude Code gibi yapay zekâ oturumları da listelenir (`claude · my-shop`).
- **Zorla Kapat:** Yalnızca süreç normal durdurma isteğine uymazsa, ayrı bir onayla sunulur.
- **Geliştirici Filtresi & Whitelist:** Sistem servislerini gizleyerek sadece geliştirme araçlarına (`node`, `python`, `docker`, `go`, `vite` vb.) odaklanır.

---

## Ekran Görüntüleri

| Ağ Aktivitesi (Network Activity) | Geçmiş & Trend Takibi (History) |
| :---: | :---: |
| ![Ağ Aktivitesi](docs/assets/network_activity.png) | ![Geçmiş](docs/assets/dashboard_history.png) |
| *Aktif TCP bağlantıları, TCP durum açıklamaları.* | *Günlük RAM pikleri, ortalama CPU ve port sayısı trendleri.* |

| Otomatik Kural Motoru (Rule Engine) | Proje Port Tarayıcısı (Project Scanner) |
| :---: | :---: |
| ![Kural Motoru](docs/assets/portguard_rules.png) | ![Proje Tarayıcısı](docs/assets/portguard_scan_project.png) |
| *Eşik tabanlı RAM/CPU ihlal tespiti ve otomatik bildirim/sonlandırma.* | *Proje dosyalarından port analizi ve canlı çakışma uyarıları.* |

| Geliştirici Servisleri (Dev Mode) | Ayarlar Paneli (Settings) |
| :---: | :---: |
| ![Dashboard Dev](docs/assets/dashboard_dev.png) | ![Settings](docs/assets/settings.png) |
| *Yalnızca Node, Python, Docker vb. geliştirici araçlarını gösterir.* | *Kalıcı ayarlar, RAM sınırları, güncelleme kontrolü ve tema yönetimi.* |

---

## Kurulum ve Kullanım (How to Install & Run)

PortGuard'ı kullanmak için iki farklı yöntem bulunmaktadır:

### Yöntem 1: Hazır Kurulum Paketini İndirme (.dmg - Önerilen)

1. GitHub Releases sayfasından veya `dist/PortGuard-Installer.dmg` dosyasını bilgisayarınıza indirin.
2. İndirdiğiniz `.dmg` dosyasına çift tıklayın.
3. `PortGuard.app` simgesini **Applications (Uygulamalar)** klasörüne sürükleyip bırakın.
4. Uygulamayı çalıştırın. PortGuard menü çubuğunuzda ve Dock üzerinde aktifleşecektir.

> **⚠️ Önemli Not (Bilinmeyen Geliştirici Uyarısı):**
> PortGuard açık kaynaklı bağımsız bir proje olduğundan, ilk açılışta macOS güvenlik duvarı (Gatekeeper) *"PortGuard açılamıyor çünkü geliştiricisi doğrulanamıyor"* uyarısı verebilir. 
> **Çözüm:** Uygulamayı bir kez açmayı deneyin, ardından `Sistem Ayarları -> Gizlilik ve Güvenlik` menüsünden **"Yine de Aç"** butonuna tıklayın. macOS 14 ve öncesinde uygulamaya **sağ tıklayıp Aç** da diyebilirsiniz.

---

### Yöntem 2: Kaynak Koddan Derleme (Developer Build)

PortGuard projesini kendi bilgisayarınızda derleyip çalıştırmak isterseniz:

1. **Repoyu klonlayın:**
   ```bash
   git clone https://github.com/okutaybozkurt/PortGuard.git
   cd PortGuard
   ```

2. **Testleri çalıştırın:**
   ```bash
   swift test
   ```

3. **Uygulamayı derleyin ve paketleyin:**
   ```bash
   chmod +x scripts/build_app.sh
   ./scripts/build_app.sh
   ```
   *Derlenen `.app` paketi ve `.dmg` kurulum kalıbı `dist/` klasörü içerisine oluşturulacaktır.*

4. **Uygulamayı çalıştırın:**
   ```bash
   open dist/PortGuard.app
   ```

---

### Yöntem 3: Terminalden Kurulum / Güncelleme

Tarayıcı açıp `.dmg` indirmeden, doğrudan terminalden kurmak veya var olan bir kurulumu güncellemek için:

1. **Çalışan sürümü kapatın:**
   ```bash
   killall PortGuard 2>/dev/null
   ```

2. **En son sürümü indirin:**
   ```bash
   curl -L -o ~/Downloads/PortGuard.zip https://github.com/okutaybozkurt/PortGuard/releases/latest/download/PortGuard-macOS.zip
   ```

3. **Arşivi çıkarın:**
   ```bash
   unzip -o ~/Downloads/PortGuard.zip -d ~/Downloads
   ```

4. **Applications klasörüne kurun:**
   ```bash
   rm -rf /Applications/PortGuard.app
   mv ~/Downloads/PortGuard.app /Applications/PortGuard.app
   ```

5. **Karantina bayrağını temizleyin ve başlatın:**
   ```bash
   xattr -dr com.apple.quarantine /Applications/PortGuard.app
   open /Applications/PortGuard.app
   ```

Tüm adımları tek satırda çalıştırmak isterseniz:

```bash
killall PortGuard 2>/dev/null; curl -L -o ~/Downloads/PortGuard.zip https://github.com/okutaybozkurt/PortGuard/releases/latest/download/PortGuard-macOS.zip && unzip -o ~/Downloads/PortGuard.zip -d ~/Downloads && rm -rf /Applications/PortGuard.app && mv ~/Downloads/PortGuard.app /Applications/PortGuard.app && xattr -dr com.apple.quarantine /Applications/PortGuard.app && open /Applications/PortGuard.app
```

`releases/latest/download/...` adresi her zaman en güncel sürüme işaret eder; yeni bir sürüm yayınlandığında komut değişmeden aynı şekilde çalışır.

---

## Mimari ve Tasarım Prensipleri

PortGuard, **SOLID prensipleri**, **Clean Code standartları** ve **Yazılım Tasarım Kalıpları (Design Patterns)** ile geliştirilmiştir:

- **Single Responsibility Principle (SRP):** Komut çalıştırma (`ShellCommandExecutor`), çıktı ayrıştırma (`LsofOutputParser`) ve filtreleme (`DevProcessFilter`) bağımsız sınıflara bölünmüştür.
- **Open/Closed Principle (OCP) & Strategy Pattern:** Filtreleme kuralları `ProcessFilterStrategyProtocol` ile esnek hale getirilmiştir.
- **Dependency Inversion (DIP) & Dependency Injection (DI):** `PortMonitorEngine` ViewModel'i protokollere bağımlıdır, %100 izole unit test edilebilirliğe sahiptir (`MockCommandExecutor`).
- **Facade Pattern:** `ProcessManager`, tüm arka plan işlemlerini tek bir sade API arkasında koordine eder.

---

## Güvenlik ve Gizlilik (Security & Privacy Audit)

**Yerel Çalışma, Minimal Ağ Erişimi, Sıfır Telemetri:**
- Port/RAM/CPU izleme tamamen yerel çalışır — bilgisayarınızdaki macOS sistem komutları (`/usr/sbin/lsof`, `/bin/ps`) üzerinden gerçekleştirilir, hiçbir veri dışarı gönderilmez.
- PortGuard'ın yaptığı **tek** ağ isteği, GitHub'ın herkese açık Releases API'sine (`api.github.com/repos/okutaybozkurt/PortGuard/releases/latest`) atılan, en son sürümü öğrenmeye yönelik istektir. Bu istek, Ayarlar'daki "Güncellemeleri Denetle" butonuna basınca ve **yalnızca güncelleme bildirimine izin verdiyseniz** günde en fazla bir kez yapılır. İzni Ayarlar'dan istediğiniz zaman kapatabilirsiniz.
- Analitik, çökme raporlama veya kullanım takibi (telemetri) yoktur.
- Proje içerisinde hiçbir API anahtarı, gizli şifre veya harici kimlik bilgisi (credentials/secrets) bulunmamaktadır.

---

## Lisans

Bu proje **MIT Lisansı** ile lisanslanmıştır. Detaylar için [LICENSE](LICENSE) dosyasına göz atabilirsiniz.

*Geliştirici:* [Orhan Kutay Bozkurt](https://github.com/okutaybozkurt)
