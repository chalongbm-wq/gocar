# GoCar — Flutter App for Apple CarPlay & Android Auto

โปรเจกต์ต้นแบบแอพรถยนต์ที่พัฒนาด้วย **Flutter** ชุดโค้ดเดียวตามเกณฑ์ทางการของทั้ง **Apple CarPlay** และ **Android Auto** ครอบคลุม 3 ความสามารถหลัก:

1. **Live Audio & Radio API**: เชื่อมต่อ **Radio Browser API** (สถานีวิทยุไทย/สากลจริง ฟรีไม่ต้องใช้ API Key) + ค้นหาสถานี + **รายการโปรด (Favorites)** และ **ประวัติการฟังล่าสุด (Recents)** ที่ซิงก์ขึ้นจอรถอัตโนมัติ
2. **EV Charging & POI Locator**: ค้นหาจุดชาร์จรถไฟฟ้า (EV) ใกล้เคียงด้วย **OpenStreetMap Overpass API** (ฟรี) หรือ **OpenChargeMap API** พร้อมปุ่มนำทาง และ Native Car Templates ทั้ง Android Auto (`PlaceListMapTemplate`) และ Apple CarPlay (`CPPointOfInterestTemplate`)
3. **Parked-Only Safety Video Mode**: โหมดรับชมวิดีโอเฉพาะตอนรถจอดสนิท (Fail-Closed Safety Gate) ตรวจจับสถานะเกียร์/ความเร็ว GPS พร้อมหยุดและซ่อนวิดีโอทันทีเมื่อรถเคลื่อนที่

---

## สถาปัตยกรรมระบบ (Architecture)

```mermaid
flowchart TD
    RadioAPI["RadioBrowserRepository\n(Radio Browser API + Fallback)"]
    Store["UserMediaStore\n(Favorites + Recents)"]
    EvAPI["PublicEvStationRepository\n(Overpass / OpenChargeMap)"]
    Safety["DrivingStateService\n(Car Hardware / GPS Parked Gate)"]

    Catalog["GoCarCatalog (4 Tabs)\nวิทยุสด | รายการโปรด | ฟังล่าสุด | พอดแคสต์"]
    Handler["GoCarAudioHandler\n(audio_service + just_audio)"]
    UI["Flutter Phone UI\n(Audio | EV POI | Parked Video)"]

    AAAudio["Android Auto Audio\n(MediaBrowserService)"]
    AAEv["Android Auto EV POI\n(GoCarEvCarAppService / PlaceListMapTemplate)"]
    CPNative["Apple CarPlay\n(CarPlaySceneDelegate + EvCarPlayTemplateBuilder)"]

    RadioAPI --> Catalog
    Store --> Catalog
    Catalog --> Handler
    Handler <--> AAAudio
    Handler <--> CPNative
    EvAPI --> UI
    EvAPI -.-> AAEv
    EvAPI -.-> CPNative
    Safety --> UI
    UI <--> Handler
```

---

## โครงสร้างไฟล์สำคัญ

```text
gocar/
├── pubspec.yaml
├── lib/
│   ├── main.dart                           # เริ่มต้น Services, AudioService, CarPlayBridge
│   ├── models/
│   │   ├── media_catalog.dart              # Catalog กลาง 4 แท็บ (รองรับกฎสูงสุด 4 แท็บของ CarPlay)
│   │   └── ev_station.dart                 # โมเดลจุดชาร์จ EV + คำนวณระยะทาง Haversine
│   ├── services/
│   │   ├── radio_repository.dart           # RadioDataSource + Radio Browser API (เปลี่ยนเป็น API ตัวเองได้ง่าย)
│   │   ├── user_media_store.dart           # บันทึก Favorites / Recents ด้วย SharedPreferences
│   │   ├── gocar_audio_handler.dart        # ตัวเล่นเสียง + Android Auto MediaBrowser + Voice Search
│   │   ├── ev_station_repository.dart      # EvStationDataSource + Overpass / OpenChargeMap API
│   │   ├── driving_state_service.dart      # ตรวจจับสถานะจอดรถ (Fail-Closed + Debug Simulator)
│   │   └── carplay_bridge.dart             # MethodChannel เชื่อม Dart <-> Swift CarPlay
│   └── ui/
│       ├── home_screen.dart                # หน้าหลัก 3 หมวด (วิทยุ & เสียง | จุดชาร์จ EV | โหมดจอดรถ)
│       ├── ev_stations_screen.dart         # ค้นหา/กรองจุดชาร์จ DC Fast + ปุ่มนำทาง
│       └── parked_media_screen.dart        # หน้าจอวิดีโอเฉพาะตอนรถจอดสนิท + Safety Lockout
├── android/
│   └── app/
│       ├── build.gradle.kts                # เพิ่ม androidx.car.app:app:1.8.0
│       └── src/main/
│           ├── AndroidManifest.xml         # ประกาศ AudioService + GoCarEvCarAppService
│           ├── res/xml/automotive_app_desc.xml
│           └── kotlin/com/gocar/app/
│               ├── MainActivity.kt         # AudioServiceActivity
│               └── car/GoCarEvCarAppService.kt # Android Auto EV POI (PlaceListMapTemplate)
├── ios/
│   └── Runner/
│       ├── Info.plist                      # Audio background, Location permission, Multi-Scene
│       ├── Runner.entitlements             # com.apple.developer.carplay-audio
│       ├── AppDelegate.swift               # Shared FlutterEngine สำหรับ iPhone + CarPlay
│       ├── SceneDelegate.swift             # หน้าจอหลักบน iPhone
│       ├── CarPlaySceneDelegate.swift      # หน้าจอ CarPlay Audio (ซิงก์แท็บแบบ Real-time)
│       └── EvCarPlayTemplateBuilder.swift  # หน้าจอ CarPlay EV POI (CPPointOfInterestTemplate)
└── test/media_catalog_test.dart            # Unit tests ครบทุกฟีเจอร์
```

---

## 1. สิ่งที่ต้องติดตั้ง (Prerequisites)

- **Windows (สำหรับพัฒนา + ทดสอบ Android Auto ได้ทันที)**
  1. [Flutter SDK](https://docs.flutter.dev/get-started/install/windows) (Dart >= 3.4)
  2. [Android Studio](https://developer.android.com/studio) พร้อม Android SDK (API 35) และ Android Emulator
  3. **Android Auto Desktop Head Unit (DHU)** — ติดตั้งได้จาก Android Studio > **SDK Manager** > แท็บ **SDK Tools** > ติ๊กเลือก **Android Auto Desktop Head Unit Emulator**
- **macOS (จำเป็นสำหรับการ Build และทดสอบ Apple CarPlay)**
  1. Flutter SDK + Xcode 15/16+ + CocoaPods

---

## 2. การเตรียมโปรเจกต์ครั้งแรก (First-Time Setup)

```powershell
cd d:\xampp\htdocs\gocar

# 1. สำรองไฟล์ที่ตั้งค่าไว้แล้วก่อนด้วย Git
git init
git add .
git commit -m "Initial GoCar CarPlay & Android Auto app"

# 2. ให้ Flutter สร้างไฟล์ scaffold ที่ขาดอยู่ (เช่น gradlew, Runner.xcodeproj, app icons)
flutter create . --org com.gocar --platforms=android,ios

# 3. คืนค่าไฟล์ที่เราตั้งค่าไว้แล้วหากถูกเขียนทับ
git checkout -- lib/ test/ android/app/build.gradle.kts android/app/src/main/AndroidManifest.xml android/app/src/main/res/xml/automotive_app_desc.xml android/app/src/main/kotlin/com/gocar/app/MainActivity.kt ios/Runner/Info.plist ios/Runner/AppDelegate.swift

# 4. ดาวน์โหลดแพ็กเกจและรัน Unit Tests
flutter pub get
flutter test
```

> **หมายเหตุสำหรับ iOS (บน macOS):** เปิด `ios/Runner.xcworkspace` ใน Xcode แล้วเพิ่มไฟล์ `SceneDelegate.swift`, `CarPlaySceneDelegate.swift`, `EvCarPlayTemplateBuilder.swift` และ `Runner.entitlements` เข้า Target `Runner` พร้อมตั้งค่า **Code Signing Entitlements** เป็น `Runner/Runner.entitlements`

---

## 3. วิธีทดสอบแต่ละฟีเจอร์

### A. ทดสอบ Android Auto บน Windows (ด้วย DHU)
1. รันแอพบน Android Emulator (ที่มี Google Play): `flutter run`
2. เปิด Android Auto Settings > แตะ **Version** 10 ครั้งเพื่อเปิด Developer Mode > เมนู 3 จุด > **Developer settings** > เปิด **Unknown sources** > กด **Start head unit server**
3. รันคำสั่งเชื่อมต่อ DHU:
   ```powershell
   adb forward tcp:5277 tcp:5277
   & "$env:LOCALAPPDATA\Android\Sdk\extras\google\auto\desktop-head-unit.exe"
   ```
4. บนจอ DHU จะเห็นทั้ง **GoCar** (แท็บวิทยุสด/รายการโปรด/ฟังล่าสุด/พอดแคสต์) และ **GoCar EV Stations** (แผนที่ + รายการจุดชาร์จ EV พร้อมปุ่มนำทาง)

### B. ทดสอบ Apple CarPlay บน macOS (ด้วย Xcode Simulator — พร้อมรันทันที)
โปรเจกต์ `ios/Runner.xcodeproj` และ `ios/Podfile` ถูกผูกไฟล์ CarPlay (`AppDelegate.swift`, `SceneDelegate.swift`, `CarPlaySceneDelegate.swift`, `EvCarPlayTemplateBuilder.swift`, `Runner.entitlements`) และตั้งค่า `CODE_SIGN_ENTITLEMENTS` + Bundle ID (`com.gocar.app`) ไว้ครบถ้วนแล้ว ไม่ต้องลากไฟล์เพิ่มเองใน Xcode:

```bash
# บนเครื่อง Mac
flutter pub get
cd ios && pod install && cd ..
flutter run
```

1. เมื่อแอพเปิดบน iOS Simulator (iOS 15+) ให้เลือกเมนูด้านบนของ Simulator:
   **`I/O` > `External Displays` > `CarPlay`**
2. หน้าต่าง **Apple CarPlay Simulator** จะเปิดขึ้นข้างๆ กดไอคอน **GoCar** จะเห็น **4 แท็บ** (`วิทยุสด`, `รายการโปรด`, `ฟังล่าสุด`, `พอดแคสต์ & เพลง`) และหน้า **Now Playing** ทันที (ทดสอบได้ฟรีโดยยังไม่ต้องมี Apple Developer Program)
3. **หากยังไม่มีเครื่อง Mac:** สามารถ Push โปรเจกต์ขึ้น GitHub เพื่อรัน Workflow `.github/workflows/ios-carplay-build.yml` บน `macos-15` เพื่อตรวจสอบการคอมไพล์ Swift CarPlay และดาวน์โหลดไฟล์ `Runner.app` อัตโนมัติได้ทันทีครับ

### C. ทดสอบโหมดจอดรถ (Parked-Only Safety Gate)
1. เปิดแท็บ **โหมดจอดรถ** บนแอพ (ในโหมด Debug)
2. สลับปุ่มจำลองสถานะรถระหว่าง **จอด (P)** และ **ขับ (D)**:
   - เมื่อสลับเป็น **จอด (P)**: ปลดล็อกตัวเล่นวิดีโอและเล่นสตรีมทดสอบได้ (พร้อมหยุดวิทยุเบื้องหลังอัตโนมัติ)
   - เมื่อสลับเป็น **ขับ (D)**: หยุดวิดีโอและแสดงหน้าจอล็อกเพื่อความปลอดภัยทันที (ปุ่มจำลองนี้ถูกปิดอัตโนมัติใน Release Build ด้วย `kDebugMode`)

---

## 4. วิธีเปลี่ยนไปใช้ API ของคุณเองในอนาคต

โค้ดถูกแยก Interface ไว้ชัดเจน เปลี่ยนแหล่งข้อมูลได้โดยไม่ต้องแก้โค้ด UI หรือ CarPlay/Android Auto:
- **เปลี่ยน API วิทยุ/เพลง**: สร้างคลาสใหม่ที่ `implements RadioDataSource` ใน [radio_repository.dart](lib/services/radio_repository.dart) แล้วส่งเข้า `GoCarAudioHandler` ใน [main.dart](lib/main.dart)
- **เปลี่ยน API จุดชาร์จ EV**: สร้างคลาสใหม่ที่ `implements EvStationDataSource` ใน [ev_station_repository.dart](lib/services/ev_station_repository.dart) (หรือใส่ `openChargeMapApiKey` ที่ `PublicEvStationRepository(openChargeMapApiKey: 'YOUR_KEY')`)

---

## 5. ข้อควรระวังสำคัญก่อนส่งขึ้น App Store / Google Play

ทั้ง Apple และ Google มีกฎเรื่อง **หมวดหมู่หลักของแอพบนจอรถ**:

- **Apple CarPlay Entitlement:** โดยปกติ Apple จะอนุมัติ **1 Entitlement หลักต่อ 1 Bundle ID**
  - หากปล่อยเป็นแอพ **วิทยุ/เพลง**: ใช้ `com.apple.developer.carplay-audio` (ค่าเริ่มต้นของโปรเจกต์นี้) และให้ฟีเจอร์จุดชาร์จ EV ทำงานบนหน้าจอมือถือ
  - หากปล่อยเป็นแอพ **จุดชาร์จ EV**: ขอสิทธิ์ `com.apple.developer.carplay-charging` และให้ `CarPlaySceneDelegate.swift` เรียก `EvCarPlayTemplateBuilder.buildTemplate(...)` แสดงบนจอ CarPlay (แนะนำใช้ Flutter Flavors หากต้องการ Build แยกเป็น 2 แอพจากโค้ดชุดเดียวกัน)
- **Google Play (Android Auto):** ก่อนส่งขึ้น Production ให้เลือกเปิด `<service>` ใน `AndroidManifest.xml` และ `<uses>` ใน `automotive_app_desc.xml` ให้ตรงกับ Release Track ที่ยื่นตรวจใน Google Play Console (Media หรือ POI)
- **Parked-Only Video:** สำหรับการแสดงวิดีโอบนหน้าจอรถยนต์โดยตรง ต้องปฏิบัติตาม API ทางการของ Android for Cars Video App / Apple Video-in-the-Car (ซึ่งระบบรถจะอนุญาตเฉพาะตอนเข้าเกียร์ P เท่านั้น)
