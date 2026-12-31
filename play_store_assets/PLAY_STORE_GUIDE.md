# คู่มือส่งแอป GoCar ขึ้น Google Play Store (Android + Android Auto)

ข้อมูลสำคัญของโปรเจกต์ที่เตรียมไว้ให้เรียบร้อยแล้ว:
- **Package Name (`applicationId`)**: `com.chalong.gocar`
- **Version**: `1.6.3 (versionCode: 17)`
- **Target SDK / Compile SDK**: Android 16 (API 36)
- **Android Auto Category**: Media (`<uses name="media" />` + `MediaBrowserService`)
- **ไฟล์ `.aab` ที่เซ็นพร้อมอัปโหลด**: `build/app/outputs/bundle/release/app-release.aab`
- **Upload Keystore (สำคัญมาก — ห้ามทำหาย!)**:
  - `android/app/upload-keystore.jks`
  - `android/key.properties`
  - *(ทั้ง 2 ไฟล์ถูกใส่ไว้ใน `.gitignore` แล้ว ไม่ถูก push ขึ้น GitHub — กรุณาสำรองเก็บไว้ใน Google Drive / USB)*

---

## ขั้นตอนที่ 1: สมัครบัญชี Google Play Console ($25 จ่ายครั้งเดียว)
1. เข้าไปที่ https://play.google.com/console/signup ด้วยบัญชี Gmail ที่ต้องการใช้เป็นผู้พัฒนา
2. เลือกประเภทบัญชี **Personal (บุคคลธรรมดา)**
3. ชำระค่าธรรมเนียมลงทะเบียน **\$25 USD** (บัตรเครดิต/เดบิต หรือ TrueMoney Mastercard)
4. ยืนยันตัวตน (Identity Verification) ด้วยบัตรประชาชนหรือพาสปอร์ต + ยืนยันเบอร์โทรและอีเมล (ปกติอนุมัติภายใน 1–3 วัน)

---

## ขั้นตอนที่ 2: เปิด GitHub Pages สำหรับลิงก์ Privacy Policy (ฟรี)
โปรเจกต์ได้สร้างไฟล์ `docs/privacy-policy.html` ไว้เรียบร้อยแล้ว:
1. เปิด GitHub Repo `https://github.com/chalongbm-wq/gocar/settings/pages`
2. ตรง **Build and deployment > Source** เลือก **Deploy from a branch**
3. เลือก Branch: **`main`** และ Folder: **`/docs`** แล้วกด **Save**
4. รอประมาณ 1–2 นาที จะได้ลิงก์ Privacy Policy ใช้งานจริงทันที:
   `https://chalongbm-wq.github.io/gocar/privacy-policy.html`

---

## ขั้นตอนที่ 3: สร้างแอปและกรอกข้อมูล Store Listing ใน Google Play Console

### ข้อมูลหน้าแอป (ภาษาไทย)
- **App name (ชื่อแอป)**: `GoCar - วิทยุรถยนต์ & แผนที่ EV`
- **Short description (คำอธิบายสั้น ≤ 80 ตัวอักษร)**:
  `แดชบอร์ดรถยนต์ 3 มิติ วิทยุออนไลน์ แผนที่จุดชาร์จ EV และรองรับ Android Auto`
- **Full description (คำอธิบายเต็ม)**:
```
GoCar แอปคู่ใจคนใช้รถยนต์และรถยนต์ไฟฟ้า (EV) ในประเทศไทย รวมทุกฟีเจอร์สำคัญไว้ในหน้าเดียว ใช้งานง่าย ปลอดภัย รองรับการควบคุมสื่อบน Android Auto

ฟีเจอร์หลัก:
• แดชบอร์ด 3D ปรับแต่งได้เอง: แสดงเวลา สภาพอากาศ ค่าฝุ่น PM2.5 ความเร็ว GPS ระยะทางทริป และเลือกโมเดลรถหรือสัตว์เลี้ยง 3D สุดน่ารัก พร้อมแอนิเมชันล้อหมุนและขยับตัวตามความเร็วจริง
• วิทยุออนไลน์ไทยและสากล (รองรับ Android Auto): ฟังวิทยุสด ค้นหาสถานี บันทึกรายการโปรด และประวัติการฟังล่าสุด พร้อมควบคุมผ่านพวงมาลัยและหน้าจอ Android Auto
• แผนที่สถานีชาร์จ EV ทั่วไทย: ค้นหาจุดชาร์จใกล้เคียง กรองตามเครือข่ายและกำลังไฟ พร้อมเปิดนำทางไปยังจุดชาร์จได้ทันที
• เครื่องเล่นวิดีโอในเครื่อง (โหมดปลอดภัยขณะจอดรถ): เปิดดูไฟล์วิดีโอจากเครื่องของคุณพร้อมระบบตัดภาพอัตโนมัติตามความเร็ว GPS เพื่อความปลอดภัยในการขับขี่
• เว็บเบราว์เซอร์ในรถ: เข้าถึงเว็บข่าวสาร พยากรณ์อากาศ และสื่อต่างๆ ได้สะดวกขณะจอดพักรถ
```

### ข้อมูลหน้าแอป (English - Default / International)
- **App name**: `GoCar - Car Dashboard & EV Map`
- **Short description**:
  `3D Car Dashboard, Live Online Radio for Android Auto, and Thailand EV Map.`
- **Full description**:
```
GoCar is a modern in-car companion app designed for drivers and EV owners, featuring a customizable 3D dashboard, live online radio with Android Auto media support, nearby EV charging map, and parked-only local video playback.

Key Features:
• Customizable 3D Car Dashboard: Real-time GPS speedometer, compass, trip computer, local weather & PM2.5, with animated 3D vehicles and cute companions.
• Live Online Radio & Android Auto Audio: Stream live radio stations, save favorites, browse listening history, and control playback safely from your car's Android Auto display.
• EV Charging Station Map: Discover nearby charging stations, filter by network/power, and launch turn-by-turn navigation in one tap.
• Local Video Player with Parked-Only Safety Mode: Play videos stored on your device with GPS speed-based visual safety cutoff while driving.
```

### รูปภาพที่เตรียมไว้แล้วในโฟลเดอร์ `play_store_assets/`
- **App icon (512 × 512 px)**: `play_store_assets/app_icon_512x512.png`
- **Feature graphic (1024 × 500 px)**: `play_store_assets/feature_graphic_1024x500.png`
- **Phone screenshots**: แคปหน้าจอจากมือถือ Android หรือ Emulator อย่างน้อย 2–4 รูป (หน้า Home 3D Dashboard, หน้า Radio, หน้า EV Map, หน้า Video)

---

## ขั้นตอนที่ 4: การกรอกแบบฟอร์ม App Content & Permissions (ให้ผ่านรีวิวไว)
1. **Privacy Policy**: ใส่ `https://chalongbm-wq.github.io/gocar/privacy-policy.html`
2. **Data Safety**:
   - *"Does your app collect or share any of the required user data types?"* -> เลือก **No** (ตำแหน่งและวิดีโอประมวลผลเฉพาะบนอุปกรณ์ ไม่มีการส่งข้อมูลระบุตัวตนเข้าเซิร์ฟเวอร์ผู้พัฒนา)
3. **App Category**: เลือก **Auto & Vehicles** (หรือ **Music & Audio**)
4. **Permissions Declarations (ถ้า Play Console ถาม)**:
   - **Location**: ใช้แสดงความเร็ว GPS, เข็มทิศ, สภาพอากาศท้องถิ่น, สถานีชาร์จ EV ใกล้เคียง และระบบตรวจสอบสถานะรถจอด
   - **Photo & Video Permissions (`READ_MEDIA_VIDEO`)**: ใช้ในฟีเจอร์หลักแท็บ "Video" เพื่อให้ผู้ใช้เลือกและเล่นไฟล์วิดีโอจากคลังในอุปกรณ์ของตนเอง
   - **Foreground Service (`mediaPlayback`)**: ใช้สำหรับเล่นเสียงวิทยุออนไลน์ต่อเนื่องและซิงก์กับหน้าจอ Android Auto / Bluetooth รถยนต์
5. **เปิดรองรับ Android Auto**:
   - ไปที่เมนู **Test and release > Setup > Advanced settings > Form factors**
   - กด **+ Add form factor** -> เลือก **Android Auto** -> กดยืนยัน

---

## ขั้นตอนที่ 5: อัปโหลดไฟล์ `.aab` และทำ Closed Testing (12 คน / 14 วัน)
1. เริ่มต้นอัปโหลด `app-release.aab` ที่เมนู **Internal testing** ก่อนเพื่อทดสอบโหลดลงมือถือ Android ของตัวเองและต่อ Android Auto บนรถจริงทันที
2. เมื่อพร้อมปล่อยสาธารณะ ย้ายบิลด์ไปที่ **Closed testing** และเชิญผู้ทดสอบอย่างน้อย **12 คน** (อีเมล Gmail) ให้กด Opt-in และติดตั้งใช้งานต่อเนื่องอย่างน้อย **14 วัน** ตามเกณฑ์บัญชีบุคคลธรรมดาของ Google Play
3. หลังครบ 14 วัน กด **Apply for Production** -> ส่งรีวิวเพื่อขึ้น Google Play Store สาธารณะได้เลยครับ
