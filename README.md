# Health Wrapped (Android APK)

A **100% on-device**, privacy-first Flutter Android app that turns your **Google Health Takeout** archive into an interactive, Spotify Wrapped-style year in review — with crisp **1080×1920 (9:16)** story cards ready to share to **Instagram Stories**.

## Privacy First — Zero Network Access

- **Zero `INTERNET` permission** in release APKs (`android/app/src/release/AndroidManifest.xml` explicitly removes `INTERNET` and `ACCESS_NETWORK_STATE`, and GitHub Actions verifies this with `aapt2` on every build).
- **Zero cloud uploads or analytics**: your `.zip` archive is streamed and parsed directly on your phone.
- **No data leaves your device** until you explicitly tap **Share to Instagram** or **Save**.
- Temporary extracted SQLite files and rendered share cards are automatically deleted after use.

## Supported Health Export Formats

Select a `.zip` archive (or individual unzipped `.csv`, `.json`, `.tcx`, or `.db` files) via Android's native file picker:

1. **Google Fit Takeout** (`Takeout/Fit/`)
   - `Daily activity metrics/Daily activity metrics.csv` (+ per-day `YYYY-MM-DD.csv` fallback)
   - `All Sessions/*.json`
   - `Activities/*.tcx` (with automatic deduplication against Sessions JSON)
2. **Fitbit (Google) Takeout** (`Takeout/Fitbit/` — classic & newer folder layouts)
   - `steps-*.json`, `distance-*.json`, `calories-*.json`
   - `exercise-*.json`
   - `sleep-*.json`, `sleep_score.csv`
   - `resting_heart_rate-*.json`
   - `active_zone_minutes-*.csv`, `moderately/very_active_minutes-*.json`
3. **Android Health Connect Backup** (`.zip` containing `health_connect_export.db`)
   - Parsed natively via Android's built-in SQLite engine (`sqflite`) for steps, distance, calories, exercise sessions, sleep, and resting heart rate.

> **Mixed Takeout archives supported:** If your `.zip` also contains Google Photos or Drive files, Health Wrapped skips non-health entries before decompressing.

## Wrapped Slides & Metrics Included

- **Year Selector** — Switch between any calendar year in your archive or **All-Time**, plus **KM / MI** unit toggle.
- **Step Empire** — Total steps, daily average, 10,000+ step days, total distance, and relatable real-world comparisons (marathons, cross-country distances).
- **Record Breaker (Peak Day)** — Your highest step day of the year, exact date, distance, calories, and multiplier vs your average day.
- **Top 5 Exercises** — Ranked Spotify-style leaderboard by time & session count, plus your longest single workout.
- **Consistency & Rhythm** — 12-month momentum bar chart, peak month, longest active streak, strongest day of the week, and favorite workout window.
- **Engine Room (Vitals)** — Calories burned (with fun food equivalent), average resting heart rate / Heart Points, and nightly sleep stats (adapts to available data).
- **Fitness Aura** — Personalized fitness archetype (e.g., *The Dawn Strider*, *The Iron Ritualist*, *The Asphalt Chaser*, *The Cadence Machine*, *The Weekend Explorer*).
- **Shareable 1080×1920 Instagram Story Cards** — 4 switchable Spotify-style color palettes (*Neon Pulse*, *Sunset Blaze*, *Acid Pop*, *Midnight Luxe*), native Android Share Sheet (pick **Instagram Stories** or **Instagram Feed**), and **Save to Gallery** (`Photos → Health Wrapped`).

---

## Building the APK via GitHub Actions (No Local Android SDK Needed)

1. Push this directory to a new GitHub repository:
   ```bash
   cd /home/gordon/health-wrapped-app
   git init -b main
   git add .
   git commit -m "Initial Health Wrapped Android app"
   git remote add origin https://github.com/<your-username>/health-wrapped.git
   git push -u origin main
   ```
2. Open the **Actions** tab on GitHub — the **Build Android APK & AAB** workflow runs automatically:
   - Runs `flutter analyze` and `flutter test`
   - Builds `app-release.apk` and `app-release.aab`
   - Verifies the release APK has **zero `INTERNET` permission**
   - Uploads both files as downloadable build artifacts
3. **Publish a GitHub Release with the APK attached**:
   ```bash
   git tag v1.0.0
   git push origin v1.0.0
   ```
   Download `app-release.apk` from the Releases page onto your Android phone and install it!

## Optional: Signing for Google Play Store / Sideload Updates

By default, GitHub Actions signs the release APK with a debug key if no signing secrets are set (fine for personal testing). For **Google Play Store** uploads or seamless APK upgrades over GitHub Releases, generate an upload keystore once and add 4 repository secrets:

```bash
keytool -genkey -v -keystore upload-keystore.jks \
  -keyalg RSA -keysize 2048 -validity 10000 -alias upload
base64 -w 0 upload-keystore.jks
```

Add these secrets under **GitHub Repo → Settings → Secrets and variables → Actions**:
- `ANDROID_KEYSTORE_BASE64` — base64 string of `upload-keystore.jks`
- `ANDROID_KEYSTORE_PASSWORD` — keystore password
- `ANDROID_KEY_ALIAS` — `upload`
- `ANDROID_KEY_PASSWORD` — key password

Then upload `app-release.aab` to Google Play Console! Because this app only imports user-selected files and has **zero network permissions**, you can declare **"No data collected or shared"** in Play Console's Data Safety form and skip the Health Connect API review process.
