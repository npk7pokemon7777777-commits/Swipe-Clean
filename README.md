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

- **Offline by Default**: SwipeClean works 100% offline with zero accounts required. The `INTERNET` permission in `android/app/src/main/AndroidManifest.xml` is used only for optional cloud backup features (no ads, no analytics, no telemetry).
- **MediaStore + All-Files Hybrid**:
  - Images, Videos, and Audio are queried rapidly via `MediaStore` through `MethodChannel("com.swipeclean.app/storage")` and batched into a single `MediaStore.createTrashRequest` / `createDeleteRequest` system prompt on Android 11+.
  - Non-media files (PDFs, Documents, Downloads, APKs, Archives) are scanned across primary and mounted secondary storage volumes when `MANAGE_EXTERNAL_STORAGE` is granted and moved to `getExternalFilesDir(null)/recycle_bin` (hidden from gallery scanners) using atomic rename with cross-volume copy+fsync+delete fallback.
- **Background Isolates & Memory Discipline**:
  - File list parsing, partial+full SHA-1 duplicate detection (first 64 KB + last 64 KB before full-file hash), and 64-bit perceptual dHash calculation (`Hamming distance <= 8`) run in Dart `Isolate.run` workers.
  - The swipe deck paginates 30 cards at a time and uses a bounded memory + disk LRU thumbnail cache to handle 50,000+ files smoothly.
- **Personal Sideloading Note**: `MANAGE_EXTERNAL_STORAGE` is intended for personal sideloading and full internal storage cleanup; Google Play Store distribution typically restricts broad all-files access unless an app's core Play declaration qualifies.

## Optional Cloud Backup (Google Drive & Microsoft OneDrive)

- SwipeClean works 100% offline by default. Optionally connect **Google Drive**, **Microsoft OneDrive**, or both under **Settings → Cloud Accounts (Optional)** to enable the **Move to Cloud** button in swipe decks and browse/select a target cloud folder.
- **Native Google Sign-In (`google_sign_in`):** Google Drive uses native Android Sign-In with both an **Android OAuth client** (matching package `com.swipeclean.app` + your permanent release keystore SHA-1) and a **Web application OAuth client** whose Client ID is passed via `GOOGLE_DRIVE_CLIENT_ID` (`serverClientId`). Redirect URIs are **not** used for native Google Sign-In.
- **OneDrive (`ONEDRIVE_CLIENT_ID`):** Uses Microsoft OAuth PKCE with Mobile/Desktop redirect URI `com.swipeclean.app://oauth2redirect`.

### Manual Setup Checklist

1. **Create a permanent keystore once (Termux or any PC):**
   ```bash
   keytool -genkey -v -keystore swipeclean.jks -alias swipeclean -keyalg RSA -keysize 2048 -validity 10000
   ```
   - Print SHA-1:
     ```bash
     keytool -list -v -keystore swipeclean.jks -alias swipeclean
     ```
   - Encode Base64:
     ```bash
     base64 -w0 swipeclean.jks
     ```
2. **Add GitHub repository secrets** (**Settings → Secrets and variables → Actions**):
   - `KEYSTORE_BASE64`
   - `KEYSTORE_PASSWORD`
   - `KEY_ALIAS`
   - `GOOGLE_DRIVE_CLIENT_ID`
   - `ONEDRIVE_CLIENT_ID`
3. **Google Cloud Console:**
   - Enable **Google Drive API**.
   - **Google Auth Platform → Audience:** External, Testing, add your Gmail as a **Test user**.
   - **Data access:** add scope `https://www.googleapis.com/auth/drive.file` (`.../auth/drive.file`).
   - **Clients:**
     - **Android client:** package `com.swipeclean.app`, SHA-1 from step 1.
     - **Web application client:** NO redirect URI needed; copy its Client ID into GitHub secret `GOOGLE_DRIVE_CLIENT_ID`.
4. **Uninstall any older SwipeClean APK** built with a different signing key before installing the newly signed APK.
5. **Wait ~5 minutes** after saving changes in Google Auth Platform before testing sign-in on your phone.

## Known Limitations
- `Android/data` and `Android/obb` subtrees are restricted by Android 11+ scoped storage and are intentionally skipped.
- MediaStore items trashed on Android 11+ follow Android's system Trash lifecycle; non-media items are managed in SwipeClean's private external recycle bin and auto-purged on startup after the configured retention window (default 30 days).
- On this repository, an interactive React + Vite companion web preview (`src/`) is also included for browser-based UI previewing alongside the complete Flutter project (`lib/`, `android/`, `test/`, `pubspec.yaml`).
