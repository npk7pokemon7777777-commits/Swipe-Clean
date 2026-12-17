# SwipeClean

**SwipeClean** is an offline-first Android 15 (API 35) storage cleaner built with Flutter, Dart 3, Riverpod, SQLite (`sqflite`), and a custom Kotlin platform channel (`MediaStore` + Scoped/All-Files storage).

Review your phone's clutter one card at a time:
- **Swipe Right** → **Keep** (remembered locally so you never see it again)
- **Swipe Left** → **Queue to Delete** (never deletes immediately)
- **Swipe Up** → **Skip** (decide later)
- **Review Screen** → Un-queue anything, select all/none, and confirm before anything is removed
- **30-Day Recycle Bin** → Confirmed deletions wait 30 days (configurable) before auto-purge, with one-tap Restore

---

## How to Sideload & Grant Permissions on Android 15

### 1. Sideloading the APK
1. Tap the extracted `.apk` in your phone's **Files** app.
2. When prompted, tap **Settings** and turn on **Allow from this source** for your Files app, then tap **Install**.

### 2. Granting Media Access (Photos, Videos, Audio)
- When prompted in SwipeClean, choose **Allow all** (recommended).
- If you accidentally chose **Select photos and videos** (Android 14/15 partial access), SwipeClean detects it and shows an **Allow All Photos** banner that opens **App info → Permissions → Photos and videos → Always allow all**.

### 3. Granting "All Files Access" (Documents, Downloads, APKs & Non-Media Bin)
1. Tap **All Files Access** inside SwipeClean (or open **Settings → Apps → SwipeClean**).
2. Note for Android 13–15 sideloaded APKs: if **"Allow access to manage all files"** is grayed out or says *Restricted setting*, open **Settings → Apps → SwipeClean**, tap the **⋮ (top-right three dots)** → **Allow restricted settings**, verify your lock screen PIN/biometric, then return and enable **All files access**.

---

## Architecture & Key Design Decisions

- **Offline & Private**: Zero `INTERNET` or `ACCESS_NETWORK_STATE` permissions in `android/app/src/main/AndroidManifest.xml`. No ads, no analytics, no telemetry.
- **MediaStore + All-Files Hybrid**:
  - Images, Videos, and Audio are queried rapidly via `MediaStore` through `MethodChannel("com.swipeclean.app/storage")` and batched into a single `MediaStore.createTrashRequest` / `createDeleteRequest` system prompt on Android 11+.
  - Non-media files (PDFs, Documents, Downloads, APKs, Archives) are scanned across primary and mounted secondary storage volumes when `MANAGE_EXTERNAL_STORAGE` is granted and moved to `getExternalFilesDir(null)/recycle_bin` (hidden from gallery scanners) using atomic rename with cross-volume copy+fsync+delete fallback.
- **Background Isolates & Memory Discipline**:
  - File list parsing, partial+full SHA-1 duplicate detection (first 64 KB + last 64 KB before full-file hash), and 64-bit perceptual dHash calculation (`Hamming distance <= 8`) run in Dart `Isolate.run` workers.
  - The swipe deck paginates 30 cards at a time and uses a bounded memory + disk LRU thumbnail cache to handle 50,000+ files smoothly.
- **Personal Sideloading Note**: `MANAGE_EXTERNAL_STORAGE` is intended for personal sideloading and full internal storage cleanup; Google Play Store distribution typically restricts broad all-files access unless an app's core Play declaration qualifies.

## Optional Cloud Backup (Google Drive & Microsoft OneDrive)

- SwipeClean works 100% offline by default. Optionally connect **Google Drive**, **Microsoft OneDrive**, or both under **Settings → Cloud Accounts (Optional)** to enable the **Move to Cloud** button in swipe decks and browse/select a target cloud folder.
- **Zero-prompt sign-in in APK builds:** Add two repository secrets in GitHub (**Settings → Secrets and variables → Actions**):
  - `GOOGLE_DRIVE_CLIENT_ID`: Your Google Cloud OAuth Client ID (Android/Web) with redirect URI `com.swipeclean.app://oauth2redirect` (keep OAuth Consent Screen in Testing and add your Gmail under Test users).
  - `ONEDRIVE_CLIENT_ID`: Your Microsoft Entra (Azure) App Client ID with Mobile/Desktop redirect URI `com.swipeclean.app://oauth2redirect`.
  GitHub Actions passes both via `--dart-define` when compiling the APK so tapping **Connect** opens the standard Google/Microsoft account sign-in directly.

## Known Limitations
- `Android/data` and `Android/obb` subtrees are restricted by Android 11+ scoped storage and are intentionally skipped.
- MediaStore items trashed on Android 11+ follow Android's system Trash lifecycle; non-media items are managed in SwipeClean's private external recycle bin and auto-purged on startup after the configured retention window (default 30 days).
- On this repository, an interactive React + Vite companion web preview (`src/`) is also included for browser-based UI previewing alongside the complete Flutter project (`lib/`, `android/`, `test/`, `pubspec.yaml`).
