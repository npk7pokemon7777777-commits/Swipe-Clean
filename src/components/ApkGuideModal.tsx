import { FolderGit2, ShieldAlert, Smartphone, X } from 'lucide-react';

interface ApkGuideModalProps {
  onClose: () => void;
}

const PROJECT_TREE = [
  'pubspec.yaml',
  'analysis_options.yaml',
  '.github/workflows/build-apk.yml',
  'android/app/build.gradle (minSdk 26, targetSdk 35, compileSdk 35)',
  'android/app/src/main/AndroidManifest.xml (offline, zero INTERNET permission)',
  'android/app/src/main/kotlin/com/swipeclean/app/MainActivity.kt (MediaStore + SAF/All-Files channel)',
  'lib/domain/models/scanned_file.dart',
  'lib/domain/logic/ (AppFolderDetector, MonthGrouper, DuplicateDetector, DeckQueueLogic, RecycleBinLogic)',
  'lib/data/database/app_database.dart (sqflite kept, pending, bin, stats, settings)',
  'lib/data/repositories/file_scanner_repository.dart (isolates, 30-item pagination, thumbnail LRU)',
  'lib/presentation/screens/ (Onboarding, Home, SwipeDeck, FullScreenPreview, Review, Duplicates, Bin, Settings)',
  'test/ (5 unit test suites for month, app folder, duplicates, undo queue, bin purge)',
];

export function ApkGuideModal({ onClose }: ApkGuideModalProps) {
  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-label="Flutter Android APK Build Guide"
      className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/80 backdrop-blur-sm p-4"
    >
      <div className="w-full max-w-2xl max-h-[88vh] overflow-y-auto rounded-3xl bg-white dark:bg-[#131922] border border-slate-200 dark:border-slate-800 p-6 sm:p-8 shadow-2xl">
        <div className="flex items-center justify-between gap-4 pb-4 border-b border-slate-200 dark:border-slate-800">
          <div className="flex items-center gap-3">
            <Smartphone className="w-6 h-6 text-emerald-500" />
            <h2 className="text-xl font-bold">Android 15 APK &amp; Flutter Source</h2>
          </div>
          <button
            type="button"
            aria-label="Close APK guide"
            onClick={onClose}
            className="min-h-[44px] min-w-[44px] rounded-xl border border-slate-200 dark:border-slate-800 flex items-center justify-center"
          >
            <X className="w-5 h-5" />
          </button>
        </div>

        <div className="mt-5 space-y-5 text-sm text-slate-600 dark:text-slate-300">
          <div>
            <h3 className="font-bold text-slate-900 dark:text-white flex items-center gap-2 mb-2">
              <FolderGit2 className="w-4 h-4 text-emerald-500" />
              Included Flutter Project Files
            </h3>
            <ul className="space-y-1.5 font-mono-num text-xs bg-slate-50 dark:bg-[#0D1117] border border-slate-200 dark:border-slate-800 rounded-xl p-4">
              {PROJECT_TREE.map((item) => (
                <li key={item} className="truncate">
                  {item}
                </li>
              ))}
            </ul>
          </div>

          <div>
            <h3 className="font-bold text-slate-900 dark:text-white mb-2">
              Build &amp; Download APK on Your Phone (No Computer)
            </h3>
            <ol className="list-decimal list-inside space-y-1.5 text-sm">
              <li>Push or upload this repository (including <span className="font-mono-num">.github/workflows/build-apk.yml</span>) to GitHub.</li>
              <li>Open your repo&apos;s <strong>Actions</strong> tab and select <strong>Build SwipeClean Android APK</strong>.</li>
              <li>Wait ~4 minutes, then download the <strong>SwipeClean-Android-APKs</strong> zip under Artifacts.</li>
              <li>Extract the zip in Android Files and install <span className="font-mono-num">app-arm64-v8a-release.apk</span>.</li>
            </ol>
          </div>

          <div className="rounded-xl border border-amber-500/30 bg-amber-500/10 p-4 text-xs leading-relaxed">
            <p className="font-bold text-amber-500 flex items-center gap-1.5 mb-1">
              <ShieldAlert className="w-4 h-4" />
              Android 15 Sideloading Tip
            </p>
            If &ldquo;Allow access to manage all files&rdquo; appears disabled on Android 15 after sideloading, open <strong>Settings → Apps → SwipeClean → ⋮ (top right) → Allow restricted settings</strong>, then enable All files access. See <span className="font-mono-num">README.md</span> for full details.
          </div>
        </div>
      </div>
    </div>
  );
}
