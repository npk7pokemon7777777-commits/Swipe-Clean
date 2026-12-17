import { useState } from 'react';
import { Check, CheckCircle2, FileText, Trash2 } from 'lucide-react';
import { formatBytes, type ScannedFile } from '../domain/swipecleanLogic';

interface ReviewQueueViewProps {
  queue: ScannedFile[];
  onUnqueue: (ids: string[]) => void;
  onConfirmDelete: (selected: ScannedFile[]) => void;
}

export function ReviewQueueView({ queue, onUnqueue, onConfirmDelete }: ReviewQueueViewProps) {
  const [deselectedIds, setDeselectedIds] = useState<Set<string>>(() => new Set());
  const [confirmOpen, setConfirmOpen] = useState(false);

  const selected = queue.filter((f) => !deselectedIds.has(f.id));
  const selectedBytes = selected.reduce((sum, f) => sum + f.sizeBytes, 0);
  const allSelected = queue.length > 0 && selected.length === queue.length;

  const toggleItem = (id: string) => {
    setDeselectedIds((prev) => {
      const next = new Set(prev);
      if (next.has(id)) next.delete(id);
      else next.add(id);
      return next;
    });
  };

  if (queue.length === 0) {
    return (
      <div className="rounded-3xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#131922] p-10 text-center">
        <CheckCircle2 className="w-12 h-12 text-emerald-500 mx-auto mb-3" />
        <h2 className="text-xl font-bold mb-1">Review queue is empty</h2>
        <p className="text-sm text-slate-600 dark:text-slate-400">
          Swipe left on files in any deck to queue them here for final confirmation.
        </p>
      </div>
    );
  }

  return (
    <div className="flex flex-col gap-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 className="text-xl font-bold tracking-tight">Review Queue</h2>
          <p className="text-sm text-slate-500 dark:text-slate-400 tabular-nums">
            {selected.length} of {queue.length} selected · {formatBytes(selectedBytes)}
          </p>
        </div>

        <div className="flex items-center gap-2">
          <button
            type="button"
            onClick={() =>
              setDeselectedIds(allSelected ? new Set(queue.map((f) => f.id)) : new Set())
            }
            className="min-h-[44px] px-4 rounded-xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#131922] text-xs font-semibold"
          >
            {allSelected ? 'Select none' : 'Select all'}
          </button>
          {deselectedIds.size > 0 && (
            <button
              type="button"
              onClick={() => {
                onUnqueue(Array.from(deselectedIds));
                setDeselectedIds(new Set());
              }}
              className="min-h-[44px] px-4 rounded-xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#131922] text-xs font-semibold"
            >
              Un-queue unselected
            </button>
          )}
        </div>
      </div>

      <div className="grid grid-cols-2 sm:grid-cols-3 lg:grid-cols-4 gap-3">
        {queue.map((file) => {
          const isSelected = !deselectedIds.has(file.id);
          return (
            <button
              key={file.id}
              type="button"
              onClick={() => toggleItem(file.id)}
              aria-pressed={isSelected}
              className={`text-left rounded-2xl overflow-hidden border transition-all bg-white dark:bg-[#131922] ${
                isSelected
                  ? 'border-red-500 ring-2 ring-red-500/20'
                  : 'border-slate-200 dark:border-slate-800 opacity-65'
              }`}
            >
              <div className="relative aspect-[4/3] bg-slate-900 flex items-center justify-center">
                {file.previewUrl ? (
                  <img
                    src={file.previewUrl}
                    alt={file.name}
                    referrerPolicy="no-referrer"
                    className="w-full h-full object-cover"
                  />
                ) : (
                  <FileText className="w-10 h-10 text-slate-400" />
                )}
                <span
                  className={`absolute top-2.5 right-2.5 w-6 h-6 rounded-full border-2 border-white flex items-center justify-center ${
                    isSelected ? 'bg-red-500 text-white' : 'bg-black/50'
                  }`}
                >
                  {isSelected && <Check className="w-3.5 h-3.5" />}
                </span>
              </div>
              <div className="p-3">
                <p className="text-xs font-semibold truncate">{file.name}</p>
                <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5 tabular-nums">
                  {formatBytes(file.sizeBytes)} · {file.category}
                </p>
              </div>
            </button>
          );
        })}
      </div>

      <div className="flex items-center justify-end pt-2">
        <button
          type="button"
          disabled={selected.length === 0}
          onClick={() => setConfirmOpen(true)}
          className="min-h-[48px] w-full sm:w-auto px-6 rounded-xl bg-red-600 hover:bg-red-500 disabled:opacity-40 text-white text-sm font-semibold inline-flex items-center justify-center gap-2 transition-colors tabular-nums"
        >
          <Trash2 className="w-4 h-4" />
          Delete {selected.length} files ({formatBytes(selectedBytes)})?
        </button>
      </div>

      {confirmOpen && (
        <div
          role="dialog"
          aria-modal="true"
          aria-label="Confirm move to recycle bin"
          className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/80 backdrop-blur-sm p-4"
        >
          <div className="w-full max-w-md rounded-2xl bg-white dark:bg-[#131922] border border-slate-200 dark:border-slate-800 p-6 shadow-2xl">
            <h3 className="text-lg font-bold mb-2">
              Delete {selected.length} files ({formatBytes(selectedBytes)})?
            </h3>
            <p className="text-sm text-slate-600 dark:text-slate-400 mb-6">
              Files will move safely to the 30-day Recycle Bin (on Android, media uses MediaStore Trash and non-media moves to SwipeClean&apos;s private bin).
            </p>
            <div className="flex items-center justify-end gap-3">
              <button
                type="button"
                onClick={() => setConfirmOpen(false)}
                className="min-h-[44px] px-4 rounded-xl border border-slate-300 dark:border-slate-700 text-sm font-semibold"
              >
                Cancel
              </button>
              <button
                type="button"
                onClick={() => {
                  onConfirmDelete(selected);
                  setDeselectedIds(new Set());
                  setConfirmOpen(false);
                }}
                className="min-h-[44px] px-5 rounded-xl bg-red-600 hover:bg-red-500 text-white text-sm font-semibold"
              >
                Move to Bin
              </button>
            </div>
          </div>
        </div>
      )}
    </div>
  );
}
