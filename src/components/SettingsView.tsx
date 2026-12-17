import { formatBytes, type SortOption } from '../domain/swipecleanLogic';

export type ThemeChoice = 'dark' | 'light' | 'system';

interface SettingsViewProps {
  themeChoice: ThemeChoice;
  defaultSort: SortOption;
  retentionDays: number;
  hapticsEnabled: boolean;
  keptCount: number;
  binCount: number;
  freedBytes: number;
  deletedCount: number;
  onChangeTheme: (t: ThemeChoice) => void;
  onChangeDefaultSort: (s: SortOption) => void;
  onChangeRetentionDays: (d: number) => void;
  onToggleHaptics: () => void;
  onResetKeptFiles: () => void;
  onClearBin: () => void;
  onShowOnboarding: () => void;
}

export function SettingsView({
  themeChoice,
  defaultSort,
  retentionDays,
  hapticsEnabled,
  keptCount,
  binCount,
  freedBytes,
  deletedCount,
  onChangeTheme,
  onChangeDefaultSort,
  onChangeRetentionDays,
  onToggleHaptics,
  onResetKeptFiles,
  onClearBin,
  onShowOnboarding,
}: SettingsViewProps) {
  return (
    <div className="flex flex-col gap-6 max-w-2xl">
      <div>
        <h2 className="text-xl font-bold tracking-tight">Settings</h2>
        <p className="text-sm text-slate-500 dark:text-slate-400">
          Customize theme, swipe behavior, bin retention, and local memory.
        </p>
      </div>

      {/* Theme */}
      <section className="rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#131922] p-5">
        <h3 className="text-sm font-bold mb-3">Theme</h3>
        <div className="grid grid-cols-3 gap-2 p-1 rounded-xl bg-slate-100 dark:bg-[#0D1117]">
          {(['dark', 'light', 'system'] as ThemeChoice[]).map((choice) => (
            <button
              key={choice}
              type="button"
              onClick={() => onChangeTheme(choice)}
              className={`min-h-[44px] rounded-lg text-xs font-semibold capitalize transition-colors ${
                themeChoice === choice
                  ? 'bg-white dark:bg-slate-800 text-slate-900 dark:text-white shadow-sm'
                  : 'text-slate-600 dark:text-slate-400'
              }`}
            >
              {choice}
            </button>
          ))}
        </div>
      </section>

      {/* Deck & Bin preferences */}
      <section className="rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#131922] divide-y divide-slate-200 dark:divide-slate-800">
        <div className="p-5 flex items-center justify-between gap-4">
          <div>
            <p className="text-sm font-semibold">Default sort order</p>
            <p className="text-xs text-slate-500 dark:text-slate-400">Applied when opening any folder deck</p>
          </div>
          <select
            aria-label="Default sort order"
            value={defaultSort}
            onChange={(e) => onChangeDefaultSort(e.target.value as SortOption)}
            className="min-h-[44px] rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-[#0D1117] px-3 text-xs font-semibold"
          >
            <option value="largestFirst">Largest first</option>
            <option value="smallestFirst">Smallest first</option>
            <option value="newestFirst">Newest first</option>
            <option value="oldestFirst">Oldest first</option>
            <option value="nameAsc">Name A–Z</option>
          </select>
        </div>

        <div className="p-5 flex items-center justify-between gap-4">
          <div>
            <p className="text-sm font-semibold">Recycle bin retention</p>
            <p className="text-xs text-slate-500 dark:text-slate-400">Auto-purge items older than</p>
          </div>
          <select
            aria-label="Recycle bin retention days"
            value={retentionDays}
            onChange={(e) => onChangeRetentionDays(Number(e.target.value))}
            className="min-h-[44px] rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-[#0D1117] px-3 text-xs font-semibold"
          >
            {[7, 14, 30, 60, 90].map((d) => (
              <option key={d} value={d}>
                {d} days
              </option>
            ))}
          </select>
        </div>

        <div className="p-5 flex items-center justify-between gap-4">
          <div>
            <p className="text-sm font-semibold">Haptic feedback</p>
            <p className="text-xs text-slate-500 dark:text-slate-400">Vibrate softly on swipe threshold</p>
          </div>
          <button
            type="button"
            role="switch"
            aria-checked={hapticsEnabled}
            aria-label="Toggle haptic feedback"
            onClick={onToggleHaptics}
            className={`min-h-[44px] px-4 rounded-xl text-xs font-semibold transition-colors ${
              hapticsEnabled
                ? 'bg-emerald-600 text-white'
                : 'bg-slate-200 dark:bg-slate-800 text-slate-700 dark:text-slate-300'
            }`}
          >
            {hapticsEnabled ? 'On' : 'Off'}
          </button>
        </div>
      </section>

      {/* Data actions */}
      <section className="rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#131922] divide-y divide-slate-200 dark:divide-slate-800">
        <div className="p-5 flex items-center justify-between gap-4">
          <div>
            <p className="text-sm font-semibold">Reset kept files</p>
            <p className="text-xs text-slate-500 dark:text-slate-400 tabular-nums">
              {keptCount} {keptCount === 1 ? 'file' : 'files'} currently remembered as kept
            </p>
          </div>
          <button
            type="button"
            onClick={onResetKeptFiles}
            className="min-h-[44px] px-4 rounded-xl border border-slate-300 dark:border-slate-700 text-xs font-semibold hover:bg-slate-50 dark:hover:bg-slate-800"
          >
            Reset kept
          </button>
        </div>

        <div className="p-5 flex items-center justify-between gap-4">
          <div>
            <p className="text-sm font-semibold">Clear recycle bin</p>
            <p className="text-xs text-slate-500 dark:text-slate-400 tabular-nums">
              {binCount} {binCount === 1 ? 'item' : 'items'} currently in bin
            </p>
          </div>
          <button
            type="button"
            disabled={binCount === 0}
            onClick={onClearBin}
            className="min-h-[44px] px-4 rounded-xl border border-red-500/40 text-red-500 disabled:opacity-40 text-xs font-semibold hover:bg-red-500/10"
          >
            Clear bin
          </button>
        </div>

        <div className="p-5 flex items-center justify-between gap-4">
          <div>
            <p className="text-sm font-semibold">Replay intro tour</p>
            <p className="text-xs text-slate-500 dark:text-slate-400">
              View the 3-screen SwipeClean gesture guide
            </p>
          </div>
          <button
            type="button"
            onClick={onShowOnboarding}
            className="min-h-[44px] px-4 rounded-xl border border-slate-300 dark:border-slate-700 text-xs font-semibold hover:bg-slate-50 dark:hover:bg-slate-800"
          >
            Open tour
          </button>
        </div>
      </section>

      <div className="rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#131922] p-5">
        <p className="text-sm font-semibold">About SwipeClean</p>
        <p className="text-xs text-slate-500 dark:text-slate-400 mt-1 tabular-nums">
          Android 15 (API 35) · Offline-only · Lifetime space freed: {formatBytes(freedBytes)} across {deletedCount} files
        </p>
      </div>
    </div>
  );
}
