# Changelog

🇬🇧 [English](CHANGELOG.md) · 🇹🇷 **Türkçe**

Bu projedeki tüm önemli değişiklikler bu dosyada belgelenir.

## [1.1.0] - 2026-12-22

### Added
- **Proje adı:** Her süreç, çalıştığı projeyi gösteriyor: `node · my-shop` veya monorepoda `node · my-shop/web`. Proje adıyla arama yapılabiliyor. Ad, çalışma klasörünün yolundan bulunur; proje dosyaları okunmaz.
- **Yapay zekâ oturumları:** Port açan Claude Code, Codex ve Gemini süreçleri varsayılan olarak projesiyle birlikte gösteriliyor: `claude · my-shop`.
- **Zorla Kapat:** Süreç normal durdurma isteğine uymazsa ayrı bir onayla zorla kapatılabiliyor. Hiçbir zaman varsayılan düğme değildir ve otomatik kurallar bunu kullanmaz.
- **Güncelleme bildirimi:** İzin verirsen PortGuard günde en fazla bir kez GitHub'a bakar; yeni sürüm çıkınca sürüm notunu gösteren küçük bir rozet belirir.
- **Girişte Başlat:** Varsayılan olarak kapalı. PortGuard pencere açmadan menü çubuğunda başlar.

### Changed
- **Daha düzenli arayüz:** Menü çubuğu listesinde proje adı öne çıkıyor ve bilgiler tek satıra sığıyor; CPU ve RAM sütunları hizalı; kartlar aynı yükseklikte; durdur düğmesi yalnızca üzerine gelince kırmızı oluyor.
- Süreç durdurulurken ilerleme göstergesi çıkıyor.
- Durduramayacağın servisler (ör. sistemdeki MySQL) uzun süre açık diye kırmızı gösterilmiyor.

### Fixed
- `nginx` ve `php-fpm` gibi kendi başlığını yazan süreçler okunur adla görünüyor.
- "Proje Tara" düğmesinin simgesi görünmüyordu.
- "Durdur ve Yeniden Başlat", `dükkan` gibi Türkçe karakterli klasörlerde de çalışıyor.
- "Dock Üzerinde Göster" ayarı uygulama yeniden açılınca da geçerli.
- Ayarlar gerçek derleme numarasını gösteriyor.

## [1.0.5] - 2026-12-22

### Fixed
- **Dolu portlar artık "boş" gösterilmiyor.** Kontrol, sistem servislerini ve başka kullanıcıların süreçlerini de kapsıyor (ör. 3306'daki MySQL, 5000'deki AirPlay): arama, hızlı arama paleti, pinlenmiş portlar ve proje tarayıcı.
- Süreç durdurma gerçek sonucu bildiriyor: istek iletilemezse veya süreç kapanmazsa uyarı gösteriliyor.
- Kural bildirimleri ve aksiyonları her yenilemede değil, süreç başına bir kez çalışıyor.
- Birden çok port dinleyen süreç RAM ve CPU toplamında bir kez sayılıyor.
- Geliştirici filtresi tam kelime eşliyor ("Google Chrome" artık `go` ile eşleşmiyor); `ollama`, `dotnet`, `puma`, `mongod` ve benzerleri tanınıyor.
- Proje tarayıcı `package.json` dosyasında durmuyor, `.env` dosyaları, Docker Compose ve tanıdığı diğer dosyalardaki portları da birleştiriyor.
- İlk açılış macOS dilini izliyor; süreler, kurallar ve bildirimler çevrildi.
- Uygulama paketi geçerli bir ad-hoc imzayla mühürleniyor.
- Ayarlar'ı açmak artık GitHub'a istek atmıyor; güncelleme yalnızca butona basınca denetleniyor.

### Security
- Birden fazla süreci hedefleyecek PID değerleri (0, 1 ve negatifler) `kill` çağrılmadan reddediliyor.
- Durdurmadan hemen önce PID'nin hâlâ aynı sürece ve porta ait olduğu yeniden doğrulanıyor; yeniden kullanılan bir PID yanlışlıkla durdurulmuyor.

### Performance
- Liste her yenilemede bant genişliği örneğini saniyelerce beklemiyor, yenilemeler üst üste binmiyor ve yanıt vermeyen yardımcı komutlar (ör. Docker) zaman aşımına uğruyor.

### Changed
- Geçmiş 14 gün saklanıyor (uygulamanın gösterebildiği en uzun aralık). **`~/.portguard/history` içindeki daha eski dosyalar ilk açılışta silinir.**

### Removed
- Her zaman sıfır gösteren süreç bazlı bant genişliği.

## [1.0.4] - 2026-10-23

### Added
- **Port çakışma çözücü:** Meşgul portta "Durdur ve Yeniden Başlat". Komut ve çalışma dizini onay penceresinde gösterilir; argümanlar shell'de yeniden yorumlanmadan başlatılır, kill öncesi süreç yeniden doğrulanır (PID yeniden kullanımına karşı).
- **Süreç detay paneli:** Çalışma dizini, tam komut satırı, PID/PPID ve başlangıç zamanı; Finder'da göster ve kopyala.
- **Hızlı arama paleti (⌥⌘P):** Port veya süreç adıyla ara, ↩ ile (ikinci onayla) durdur, ⌘↩ ile yeniden başlat. Ayarlar'dan kapatılabilir.

### Changed
- Popover yenilendi: Port / RAM / CPU kartları ve RAM çubuklu satırlar.
- Menü çubuğu ikonu kalkan olarak kaldı; kural ihlalinde köşesinde alarm noktası belirir.
- macOS'a uygun komutlar: ⌘R yenile, ⌘F ara, ⌘D dashboard, ⌘, ayarlar; sabit genişlikli rakamlar, sistem seçim rengi, erişilebilirlik etiketleri ve popover'da tutarlı yarı saydam arka plan.

### Fixed
- Dashboard'daki çarpı (durdur) ikonu onay penceresi göstermiyordu (aynı view'daki iki SwiftUI `.alert` çakışıyordu); onay artık NSAlert ile gösterilir. Menü çubuğu popover'ındaki çarpı da artık onay ister.

### Performance
- Pencere/popover görünür değilken yenileme 20 sn'de bire iner, `nettop` ve bağlantı taraması atlanır; geçmiş kaydı dakikada en fazla bir kez yazılır; zamanlayıcı toleransı sistemin uyanmaları birleştirmesine izin verir.

### Known limitations
- Yeniden başlatma yalnızca aynı kullanıcının süreçlerinde çalışır ve ortam değişkenlerini/özgün kabuk ortamını yeniden üretmez (ör. `npm run dev` yerine `node ...` çalışır).

## [1.0.2] - 2026-08-04

### Added
- **Çoklu Seçim ve Toplu İşlem (Batch Kill):** Kullanıcılar artık dashboard üzerinden yanlarındaki kutucukları işaretleyerek birden fazla süreci tek seferde "Seçilenleri Durdur" butonuyla kapatabiliyor.
- **Süreç Bilgi Asistanı (Process Info Popover):** Süreç listesindeki servislerin (node, electron, python, docker, dart vb.) yanına eklenen (i) ikonuna tıklayarak söz konusu servisin ne işe yaradığı hakkında anında bilgi alabilirsiniz.
- **Anlık Dil Desteği (Türkçe/İngilizce):** Ayarlar bölümüne uygulamanın dilini *çalışma anında*, uygulamayı yeniden başlatmaya gerek duymadan değiştirebilen dil seçici eklendi.
- **Otomatik Güncelleme Denetleyici:** Uygulama içerisine GitHub API üzerinden en son sürümleri denetleyen ve tek tıkla kurulum (.dmg) sayfasına yönlendiren akıllı `UpdateManager` modülü eklendi.
- **Geliştirici Portfolyosu:** Ayarlar sekmesindeki geliştirici ismi doğrudan kişisel web sitesine (orhankutaybozkurt.com) yönlendirildi.
- **Yayın Otomasyonu:** Geliştiriciler için sürüm ve derleme numaralarını otomatik güncelleyen `bump_version.sh` betiği eklendi.

### Changed
- Sürüm numarası dinamik hale getirildi; kod yerine `Info.plist` üzerinden okunacak şekilde mimari güncellendi.
- README.md yeni özellikler ve güvenlik politikaları ile güncellendi.
- Süreç sonlandırma mantığı sert `kill -9` (SIGKILL) yerine daha güvenli ve kararlı olan `kill -15` (SIGTERM) ile değiştirildi.
