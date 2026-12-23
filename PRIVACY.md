# Privacy Policy — Health Wrapped

*Last updated: December 2026*

**Short version:** Health Wrapped runs **100% offline on your device**. It has **zero internet permissions**, collects **no personal or health data**, and never transmits anything to any server.

## 1. Zero Network Access
Release builds of Health Wrapped explicitly strip `android.permission.INTERNET` and `android.permission.ACCESS_NETWORK_STATE` from the Android manifest (`tools:node="remove"`). This is verified automatically on every build using Android's `aapt2` tool. The Android operating system itself prevents the app from making network connections.

## 2. How Your Health Data Is Processed
- Health Wrapped only reads archive or data files that **you explicitly choose** through Android's native Storage Access Framework file picker (e.g., Google Health, Google Fit, Fitbit Takeout `.zip` files, or Android Health Connect backup `.zip` files).
- All parsing, aggregation, and chart rendering happen locally in memory on your phone.
- If a Health Connect SQLite database (`.db`) is extracted from a `.zip` to temporary app cache for reading, it is deleted immediately after parsing finishes.
- Health Wrapped does not store your health records in any cloud database, analytics SDK, or crash reporter.

## 3. Sharing & Saving Images
- Nothing ever leaves Health Wrapped unless you explicitly tap **Share to Instagram** or **Save**.
- Tapping **Save** writes a `1080×1920` PNG image card into your device's `Pictures/Health Wrapped` album via Android's `MediaStore` API.
- Tapping **Share to Instagram** hands the generated PNG to Android's native Share Sheet so you can choose which app (such as Instagram Stories) receives it. Temporary share PNGs in app cache are automatically purged the next time the app opens.

## 4. Third-Party Services & Ads
Health Wrapped contains **no** advertisements, **no** tracking SDKs, **no** telemetry, and **no** third-party analytics.

## 5. Contact
Questions or privacy inquiries can be opened on the project's GitHub repository: https://github.com/crashgoggz-cloud/health-wrapped/issues
