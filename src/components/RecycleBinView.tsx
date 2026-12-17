import { RotateCcw, Trash2 } from 'lucide-react';
import { daysRemainingInBin, formatBytes, type RecycleBinEntry } from '../domain/swipecleanLogic';

interface RecycleBinViewProps {
  entries: RecycleBinEntry[];
  retentionDays: number;
  onRestore: (entry: RecycleBinEntry) => void;
  onDeleteForever: (entry: RecycleBinEntry) => void;
  onEmptyBin: () => void;
}

export function RecycleBinView({
  entries,
  retentionDays,
  onRestore,
  onDeleteForever,
  onEmptyBin,
}: RecycleBinViewProps) {
  const now = Date.now();
  const totalBytes = entries.reduce((sum, e) => sum + e.file.sizeBytes, 0);

  if (entries.length === 0) {
    return (
      <div className="rounded-3xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#131922] p-10 text-center">
        <Trash2 className="w-12 h-12 text-slate-400 mx-auto mb-3" />
        <h2 className="text-xl font-bold mb-1">Recycle Bin is empty</h2>
        <p className="text-sm text-slate-600 dark:text-slate-400">
          Confirmed deletions stay here for {retentionDays} days before automatic purge on app startup.
        </p>
      </div>
    );
  }

  return (
    <div className="flex flex-col gap-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 className="text-xl font-bold tracking-tight">Recycle Bin</h2>
          <p className="text-sm text-slate-500 dark:text-slate-400 tabular-nums">
            {entries.length} {entries.length === 1 ? 'item' : 'items'} ({formatBytes(totalBytes)}) · Auto-purged after {retentionDays} days
          </p>
        </div>

        <button
          type="button"
          onClick={onEmptyBin}
          className="min-h-[44px] px-4 rounded-xl border border-red-500/40 text-red-500 hover:bg-red-500/10 text-xs font-semibold transition-colors"
        >
          Empty bin
        </button>
      </div>

      <div className="flex flex-col gap-3">
        {entries.map((entry) => {
          const daysLeft = daysRemainingInBin(entry, now, retentionDays);
          return (
            <div
              key={entry.id}
              className="rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#131922] p-4 flex flex-col sm:flex-row sm:items-center justify-between gap-4"
            >
              <div className="min-w-0">
                <div className="flex items-baseline gap-2">
                  <p className="font-semibold text-sm truncate">{entry.file.name}</p>
                  <span className="font-mono-num text-xs text-slate-500 dark:text-slate-400 shrink-0 tabular-nums">
                    {formatBytes(entry.file.sizeBytes)}
                  </span>
                </div>
                <p
                  className={`text-xs mt-1 tabular-nums ${
                    daysLeft <= 5 ? 'text-red-500 font-medium' : 'text-slate-500 dark:text-slate-400'
                  }`}
                >
                  {entry.file.category} · {daysLeft} {daysLeft === 1 ? 'day' : 'days'} remaining
                </p>
              </div>

              <div className="flex items-center gap-2 shrink-0">
                <button
                  type="button"
                  onClick={() => onDeleteForever(entry)}
                  className="min-h-[44px] px-3.5 rounded-xl text-xs font-semibold text-red-500 hover:bg-red-500/10 transition-colors"
                >
                  Delete forever
                </button>
                <button
                  type="button"
                  onClick={() => onRestore(entry)}
                  className="min-h-[44px] px-4 rounded-xl bg-emerald-600/15 text-emerald-500 hover:bg-emerald-600/25 text-xs font-semibold inline-flex items-center gap-1.5 transition-colors"
                >
                  <RotateCcw className="w-3.5 h-3.5" />
                  Restore
                </button>
              </div>
            </div>
          );
        })}
      </div>
    </div>
  );
}
