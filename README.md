<p align="center">
  <img src="docs/feature_graphic.png" alt="Health Wrapped — 100% On-Device Fitness Year in Review" width="100%" />
</p>

<p align="center">
  <a href="https://github.com/crashgoggz-cloud/health-wrapped/releases/latest">
    <img src="https://img.shields.io/badge/Download-Android%20APK-C8FF00?style=for-the-badge&logo=android&logoColor=0B061F" alt="Download Android APK" />
  </a>
  <img src="https://img.shields.io/badge/Privacy-Zero%20Internet%20Permission-00F5D4?style=for-the-badge" alt="Zero Internet Permission" />
  <img src="https://img.shields.io/badge/Android-8.0%2B%20(API%2026)-1D0E4A?style=for-the-badge" alt="Android 8.0+" />
</p>

# Health Wrapped

Turn your **Google Health, Google Fit, Fitbit, or Android Health Connect** export into a fast, vibrant, Spotify Wrapped-style year in review — processed **100% offline on your phone** and exported as crisp **1080×1920** cards for **Instagram Stories**.

---

## Preview

<p align="center">
  <img src="docs/screenshots/home.png" alt="Home & Takeout Import" width="19%" />
  <img src="docs/screenshots/pizza_orbit.png" alt="Pizza Circumference Slide" width="19%" />
  <img src="docs/screenshots/hotdogs.png" alt="The Hotdog Index Slide" width="19%" />
  <img src="docs/screenshots/top_exercises.png" alt="Top 5 Exercises Slide" width="19%" />
  <img src="docs/screenshots/share_sheet.png" alt="Instagram Story Share Sheet" width="19%" />
</p>

---

## Download & Install (Android)

1. Open the [**Latest Release**](https://github.com/crashgoggz-cloud/health-wrapped/releases/latest) on your Android phone.
2. Download **`healthWrapped_V*.apk`** and tap to install *(allow installs from your browser/Files app if prompted)*.
3. Open **Health Wrapped**, tap **Preview with Demo Data** to try it right away, or tap **Choose Takeout File** to crunch your own export.

---

## Privacy Guarantee — Zero Network Access

Your health history is deeply personal. Health Wrapped is built so it **cannot** phone home:

- **Zero `INTERNET` permission** — Release APKs explicitly strip `android.permission.INTERNET` and `android.permission.ACCESS_NETWORK_STATE` via `tools:node="remove"` ([AndroidManifest.xml](android/app/src/release/AndroidManifest.xml)), and CI verifies this with `aapt2 dump permissions` on every build.
- **100% On-Device Processing** — Your `.zip` archive is streamed directly from disk using native C `zlib` across up to 4 parallel CPU workers.
- **Nothing Leaves Your Phone** until you explicitly tap **Share to Instagram** or **Save**.
- Full privacy details: [**PRIVACY.md**](PRIVACY.md)

---

## What's Inside Your Wrapped (Story Flow + Optional Stat Pages)

Tap left/right to jump, swipe horizontally, hold to pause, tap **Stats** to toggle optional metrics, switch **Year** (`2026`, `2025`, `All-Time`), or toggle **KM / MI** (`kg` / `lbs`) at any time:

| # | Slide | What It Reveals |
|---|-------|-----------------|
| 1 | **Intro Splash** | Days tracked, total workouts, and detected sources |
| 2 | **Step Empire** | Total annual steps, daily average, 10k+ days, distance & marathon equivalents |
| 3 | **Pizza Circumference** | Your annual distance turned into the crust of a giant pizza (`Diameter = Distance ÷ π`) with real-world landmark scale (*London*, *Ireland*, *UK & France*, *Texas*, *Pluto*, *the Moon*) |
| 4 | **The Hotdog Index** | Your average daily steps laid end-to-end in 6-inch hotdogs, shown as an animated hotdog parade row + annual hotdog total |
| 5 | **Record Breaker** | Your single highest-step day of the year, date, distance, calories & multiplier vs average |
| 6 | **Top 5 Exercises** | Ranked workout leaderboard by time & session count + your longest single session |
| 7 | **Consistency & Rhythm** | 12-month momentum bar chart, peak month, longest active streak, strongest weekday & preferred workout window |
| 8 | **Engine Room** | Calories burned (with pizza-slice equivalent), average resting heart rate / Heart Points, and nightly sleep stats |
| 9 | **Body Composition *(Optional)*** | Start → End **Weight** (`kg` / `lbs`) with glowing trend curve, Start → End **Body Fat %**, and **BMI** — toggle each individually via **Stats** |
| 10 | **Bonus Metrics *(Optional)*** | Start → End **VO2 Max**, average **HRV**, **Blood Oxygen (SpO2)**, **Floors Climbed**, and **Hydration** — toggle each individually via **Stats** |
| 11 | **Your Fitness Aura** | Deterministic fitness archetype (*The Dawn Strider*, *The Iron Ritualist*, *The Asphalt Chaser*, *The Cadence Machine*, *The Weekend Explorer*, etc.) |
| 12 | **Wrapped Summary** | Signature all-in-one bento card (including the Hotdog Index) ready to post |

### Instagram Stories Sharing (Photo PNG & Animated MP4 Video)
Tap **Share to Instagram** on any slide to open the **1080×1920 (9:16)** card studio:
- Toggle between **Photo (PNG)** and **Animated (MP4)** (4-second 1080×1920 H.264 video encoded 100% locally via Android's built-in hardware `MediaCodec`).
- Switch between **Wrapped Summary** or any enabled slide card (including **Pizza Orbit**, **Hotdog Index**, **Body Stats**, and **Bonus Metrics**).
- Swap between **4 color palettes** (*Neon Pulse*, *Sunset Blaze*, *Acid Pop*, *Midnight Luxe*).
- Tap **Share Video / Share to Instagram** to launch Android's native Share Sheet or **Save** straight into `Photos / Movies → Health Wrapped`.

---

## How to Export Your Google Health Data

1. **Google Health, Google Fit, or Fitbit Takeout**
   - Go to [takeout.google.com](https://takeout.google.com), click **Deselect all**, and select **Google Health**, **Fit**, and/or **Fitbit**.
   - Export as a `.zip` and download it to your phone.
2. **Android Health Connect Backup**
   - Open **Android Settings → Health Connect → Manage data → Backup & restore → Export data** (`.zip`).
3. **Select the `.zip` file(s) in Health Wrapped**
   - Multi-part Takeout export (`takeout-...-001.zip`, `002.zip`, etc.)? Long-press in Android's file picker to select **all `.zip` parts together** — Health Wrapped merges them seamlessly in parallel.
   - Even if your archive contains unrelated Takeout folders (such as Google Photos), Health Wrapped reads only the ZIP Central Directory and skips non-health entries before decompressing.

### Supported Formats
- **Google Health Takeout (`_GoogleData`)**: `steps_*.csv`, `distance_*.csv`, `calories_*.csv`, `daily_resting_heart_rate*.csv`, `exercise*.csv`, `sleep*.csv`, `active_minutes*.csv`, `weight*.csv`, `body_fat*.csv`, `body_composition*.csv`, `spo2*.csv`, `vo2_max*.csv`, `hrv*.csv`, `floors*.csv`, `hydration*.csv`
- **Google Fit Takeout**: `Daily activity metrics.csv`, `Daily Summaries.csv`, per-day `YYYY-MM-DD.csv`, `All Sessions/*.json`, `Activities/*.tcx`, `All Data/derived_com.google.*.json`
- **Fitbit Takeout (Classic & Google-migrated)**: `steps-*.json`, `distance-*.json`, `calories-*.json`, `exercise-*.json`, `sleep-*.json`, `sleep_score.csv`, `resting_heart_rate-*.json`, `active_zone_minutes-*.csv`, `moderately/very_active_minutes-*.json`, `weight-*.json` (weight, body fat, BMI), `demographic_vo2_max-*.json`, `floors-*.json`, `water_logs-*.json`, `hrv*.csv`, `oxygen_saturation*.csv`
- **Android Health Connect**: Exported `.zip` / `.db` SQLite database (steps, distance, calories, workouts, sleep, resting HR, weight, body fat, SpO2, VO2 Max, HRV, floors, hydration — aggregated natively on-device via SQLite)

---

<details>
<summary><strong>Developer Guide: Building Locally & Publishing to Google Play</strong></summary>

### Automated GitHub Actions CI/CD
Every push to `main` runs `flutter analyze`, `flutter test` (including a 365-day / 525,600-row compressed ZIP benchmark), builds both `healthWrapped_V<version>.apk` and `healthWrapped_V<version>.aab`, and verifies with `aapt2` that the release APK has zero `INTERNET` permission. Pushing a version tag (e.g. `git tag v1.0.10 && git push origin v1.0.10`) automatically publishes a GitHub Release with both binaries attached.

### Local Build (Flutter 3.44+ / JDK 17+)
```bash
flutter pub get
flutter analyze
flutter test
flutter build apk --release
flutter build appbundle --release
```

### Release Signing for Google Play Store
Generate an upload keystore once and add 4 secrets under **GitHub Repo → Settings → Secrets and variables → Actions**:
```bash
keytool -genkey -v -keystore upload-keystore.jks \
  -keyalg RSA -keysize 2048 -validity 10000 -alias upload
base64 -w 0 upload-keystore.jks
```
- `ANDROID_KEYSTORE_BASE64`
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS` (`upload`)
- `ANDROID_KEY_PASSWORD`

Store-ready Play Console graphics are included under [`docs/`](docs/):
- `docs/play_store_icon_512.png` (512×512 app icon)
- `docs/feature_graphic.png` (1024×500 feature graphic)
- `docs/screenshots/*.png` (phone screenshots)

</details>
