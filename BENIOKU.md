# SaveUp, son sürüm (1.0, build 1)

Bu klasör SaveUp'ın tek ve güncel kaynağıdır. `SaveUp.xcodeproj` dosyasını Xcode ile aç.

## Neyi temel aldım
- Temel olarak `~/Downloads/SaveUp 4` (ve aynı içerikteki `SaveUp 4.zip`) kullanıldı. Diğer kopyaların hepsi bundan daha eski.
- Paylaşılan klasördeki 7 düzeltilmiş dosya bu sürüme alındı: FinanceStore, FinanceModels, Components, SettingsView, HomeView, PlanView ve AccountsView. Diğer dosyalar iki kopyada da aynıydı.

## Düzeltilen hatalar
1. Duraklatılan tekrarlı ödeme devam ettirilince geçmiş ödemeler artık toplu eklenmiyor. Bu, güncellemeden önce duraklatılmış planlar için de geçerli.
2. Bir planın başlangıç tarihi ya da sıklığı değişince kopya kayıt oluşmuyor.
3. Arşivden geri alınan bir hesap, arşivdeyken geçen ödemeleri toplu eklemiyor.
4. Kur hesabında eski bir manuel kur yerine en güncel kur kullanılıyor. Manuel kurlar silinebiliyor.
5. "Şimdi yenile" düğmesi 8 saatlik bekleme süresine takılmıyor.
6. SaveUp'a ait olmayan JSON dosyaları yedek olarak geri yüklenemiyor, mevcut veri silinmiyor.
7. Tutar girişi tek bir ayrıştırıcıdan geçiyor. "1.500,50" ve "1,500.50" doğru okunuyor.
8. Ana sayfadaki Gelir ve Gider düğmeleri bazen formu açmıyordu. Bu düzeltildi.
9. Haftalık, yıllık ve özel bütçelerde günlük harcama hakkı artık bütçenin kendi dönemine göre hesaplanıyor.
10. Arşivlenen hedefe ayrılan para hesapta tekrar kullanılabilir hâle geliyor.
11. Özel para kaynakları da yedeğe dahil ediliyor.
12. Kayıt hatası olursa kullanıcıya bir uyarı gösteriliyor.
13. Borç takibini kaldırmadan önce onay soruluyor.
14. Kur geçmişi büyüdükçe uygulamanın yavaşlaması önlendi: kur dönüşümleri önbellekte tutuluyor ve kur kaydı tek geçişte yapılıyor.
15. Kullanılmayan SwiftData şablonu (`Item`) kaldırıldı. Bu şablon kurulamazsa uygulama açılışta çöküyordu.

## Yeni özellikler
- **Hatırlatma bildirimleri:** Tekrarlı bir gelir ya da gider eklerken "Remind me" seçeneğini açabilirsin. Bildirim o gün ya da 1, 2, 3 veya 7 gün önce saat 9:00'da gelir. Örneğin: "Bugün Maaş günü – Beklenen tutar: ₺50.000,00". Bildirim izni ilk kullanımda isteniyor. Tüm hatırlatmalar Ayarlar → Notifications bölümünden kapatılabiliyor. "Hide balances" açıksa tutar kilit ekranında gösterilmiyor. Bildirim metinleri telefonun diline göre Türkçe ya da İngilizce çıkıyor.
- **Rehberli tur:** İlk açılışta uygulama gerçek ekranlarda 18 adımlık bir tur başlatıyor. Ekran kararıyor, anlatılan düğme vurgulanıyor ve okla gösterilen bir kutuda açıklama çıkıyor. Tur sırasıyla Ana sayfa (net varlık, gelir, gider, transfer, ay seçimi, ayarlar), Hareketler (özet, dönem, tekrarlı ödemeler, işlemler), Plan (sekmeler, birikim hedefi ve borç takibi ayrı ayrı, bütçe, hesaplayıcılar) ve Analiz ekranlarını geziyor. Son adımda hatırlatmalara izin verilebiliyor. "Turu geç" ile her adımda kapatılabiliyor ve bir daha kendiliğinden açılmıyor. Ayarlar → About → "How to use SaveUp (guided tour)" ile yeniden başlatılabiliyor. Metinler telefonun diline göre Türkçe ya da İngilizce. Kod: `Tour.swift`.

- **Haftalık gün seçimi:** Weekly ya da Every two weeks seçildiğinde bir "Day" satırı çıkıyor ve "Every Monday", "Every Friday" gibi bir gün seçilebiliyor. Başlangıç tarihi seçilen güne kaydırılıyor ve "First payment: …" satırı ilk ödemenin tarihini gösteriyor. Kayıtlar, hesaplamalar ve hatırlatmalar bu günü takip ediyor. Gün, mevcut planı düzenlerken de değiştirilebiliyor.
- **Karanlık mod:** Ayarlar → Preferences → Appearance altında System, Light ve Dark seçenekleri var. Seçim kalıcı. Yeşil vurgu rengi karanlık modda okunabilmesi için açıldı, net varlık kartı ise marka yeşilinde kaldı. Tüm ekranlar karanlık modda tek tek kontrol edildi.

## App Store hazırlığı
- Uygulama ikonu eklendi (1024×1024, `Assets.xcassets/AppIcon`).
- Görünen ad SaveUp, paket kimliği `com.saveupapp.SaveUp`, sürüm 1.0, build 1.
- Kategori Finans. Şifreleme beyanı `ITSAppUsesNonExemptEncryption = NO` olarak eklendi, bu sayede yüklerken şifreleme sorusu sorulmuyor.
- Gizlilik dosyası (`PrivacyInfo.xcprivacy`) eklendi. Uygulama izleme yapmıyor ve veri toplamıyor. UserDefaults kullanımının gerekçesi CA92.1.
- Uygulama yalnızca iPhone'da ve dikey modda çalışıyor. Ekranlar iPad ve yatay mod için tasarlanmadığından bu seçim inceleme riskini azaltıyor.
- En düşük iOS sürümü 26.0. Daha önce 27.2'ydi, bu yüzden daha fazla cihaza yüklenebiliyor.

## Testler
- `SaveUpTests`: 24 birim testi. Tekrarlı ödemeler, kurlar, yedekler, hedefler, bütçeler, tutar girişi, hatırlatmalar, haftalık gün seçimi ve tema test ediliyor. Hatırlatma testlerinden biri bildirimin gerçekten geldiğini kontrol ediyor. Bu testin çalışması için simülatörde SaveUp'a bildirim izni verilmiş olmalı, rehber testi bu izni veriyor. Testler kendi geçici depolamalarını kullanıyor, uygulamadaki veriye dokunmuyor.
- `SaveUpUITests`: 10 arayüz testi ve bir açılış hızı ölçümü. Ana sayfa, sekmeler, Ayarlar, gider ekleme, hatırlatma seçeneği, rehberli tur (her adımın doğru ekranda olması, geçme, bir daha çıkmaması, izin verme, Ayarlar'dan yeniden başlatma), "Every Friday" seçimi ve karanlık mod deneniyor. Uygulama `-UITestFreshData` ile boş bir veriyle açılıyor.
- Ayrıca turun Türkçe ekran görüntülerini alan bir test var (`testTourInTurkish`), yalnızca görsel kontrol için.
- Hepsi iPhone 18 Pro ve iPhone 18 Pro Max simülatörlerinde geçti. Birim testleri hem İngilizce hem Türkçe ayarda çalıştırıldı. Release derlemesi uyarısız tamamlandı.

## App Store'a yükleme adımları
1. Xcode → SaveUp hedefi → Signing & Capabilities → Team kısmında Apple Developer hesabını seç.
2. App Store Connect'te `com.saveupapp.SaveUp` paket kimliğiyle yeni bir uygulama oluştur.
3. Xcode'da cihaz olarak "Any iOS Device" seç, ardından Product → Archive → Distribute App → App Store Connect.
4. App Store Connect'te şunları doldur: ekran görüntüleri (6.9" iPhone), açıklama, anahtar kelimeler, destek URL'si ve **gizlilik politikası URL'si** (zorunlu). Gizlilik sorularına "Veri toplanmıyor" yanıtını ver.

## Bilinen sınırlamalar (sonraki sürüm için)
- Uygulamanın ekranları İngilizce. Yalnızca rehberli tur ve bildirimler Türkçe destekliyor, ekranların tam Türkçe çevirisi henüz yok.
- Veri modelinde olup ekranı olmayan alanlar var: Face ID kilidi, bütçe devri gibi. Bunlar kullanıcıya görünmüyor, inceleme açısından sorun oluşturmaz.
- Bazı ekranlarda kullanılmayan eski kod parçaları kaldı. Uygulamanın çalışmasını etkilemiyorlar.
