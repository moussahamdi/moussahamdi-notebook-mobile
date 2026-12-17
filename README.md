# MOUSSAHAMDI Notebook Mobile — 1.0.0 (Free & Open Source)

> **هدية مجانية ومفتوحة المصدر للعالم — بدون متاجر، بدون إعلانات، بدون اشتراكات، بدون إنترنت.**
> **A 100% Free & Open-Source Gift to the World — Offline-First, Zero Ads, Zero Subscriptions, Zero Tracking.**

**Author:** Moussa Hamdi — [www.moussahamdi.com](https://www.moussahamdi.com)  
**License:** MIT License ([LICENSE](LICENSE))

---

## ✨ أبرز المزايا | Key Features

- **🎙️ Voice-First Accessibility (مصمّمة أيضاً لغير القارئين والكتّاب):**
  - Voice Notes is the **very first tab** on launch with a huge one-tap microphone button — zero typing required.
  - Every voice note automatically receives a **random bold everyday picture icon** (from 56 distinct visual icons such as 🚜 🌻 🔑 🐑 ☀️ 💧 🍎 🏠) so workers who cannot read or write can recognize and replay their recordings at a glance.
- **🌍 10 Languages Built-In (10 لغات كاملة):**
  - العربية (RTL), English, Français, Español, Deutsch, Italiano, 中文 (Chinese), 日本語 (Japanese), Русский (Russian), Türkçe (Turkish).
- **📡 Offline Wireless Exchange & Sync (تبادل ومزامنة لاسلكية بدون إنترنت):**
  - Send 1 or more selected notes (including voice notes with their random picture icons, audio, images, and specialized data) or run full two-way sync over local Wi-Fi or a phone Hotspot:
    - 📱 Phone ⇄ Phone / Tablet ⇄ Tablet
    - 💻 Phone / Tablet ⇄ Desktop PC
  - Automatic nearby device discovery (UDP `18767`) + HTTP transfer (`18766`) + optional pairing PIN.
- **🔌 Direct 1-Click USB Sync (ADB & Shared Folder):**
  - Exact 34-table SQLite parity with **MOUSSAHAMDI Notebook Desktop 1.6.5 Gold**.
- **📚 13 Specialized Note Types & Built-In Field Tools:**
  - Simple, Contacts, Satellite Map Locations (Point / Path / Polygon), Bookmarks, Citations, Timed Procedures, 6-View Calendar Appointments, Meters, Products & Prices, Comparisons, Environment (Weather / Water / Soil), Bio Experiments, and 2D/3D Engineering Sketch.
  - Sequential Audio Radio, Currency Converter, Universal Unit Converter (including Feddan / Donum), Statistics, Visual Image Search, JSON/CSV Export, and 12 WCAG Themes.

---

## 📲 التثبيت المباشر بدون متجر | Direct Install (No Store Required)

- **Android & HarmonyOS (الهواتف والتابلت):**
  Download `MOUSSAHAMDI-Notebook-Mobile-Universal.apk` from **GitHub Releases** or [www.moussahamdi.com](https://www.moussahamdi.com) and install directly.
- **iOS — iPhone & iPad (الآيفون والآيباد — iOS 15+):**
  - Download `MOUSSAHAMDI-Notebook-Mobile-iOS-Unsigned.ipa` from **GitHub Releases** and install using **AltStore**, **SideStore**, or **Sideloadly** (using a free Apple ID).
  - Or build and install directly to your iPhone/iPad from source using **Xcode** on macOS.

---

## 🛠️ البناء من الكود المصدري | Build From Source

### Android & HarmonyOS
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
```
Output: `build/app/outputs/flutter-apk/app-release.apk`

### iOS (iPhone & iPad — macOS + Xcode)
```bash
flutter pub get
cd ios && pod install && cd ..
flutter build ios --release --no-codesign
```
Or open `ios/Runner.xcworkspace` in Xcode, select your Apple ID Signing Team, and press **Run** on any connected iPhone or iPad.
