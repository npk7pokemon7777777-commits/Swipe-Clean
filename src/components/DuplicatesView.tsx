import { CopyCheck, FileText, Sparkles } from 'lucide-react';
import { formatBytes, type DuplicateGroup, type ScannedFile } from '../domain/swipecleanLogic';

interface DuplicatesViewProps {
  groups: DuplicateGroup[];
  onKeepOneAndQueueRest: (group: DuplicateGroup, chosenBest: ScannedFile) => void;
}

export function DuplicatesView({ groups, onKeepOneAndQueueRest }: DuplicatesViewProps) {
  const totalSavings = groups.reduce((s, g) => s + g.potentialSavingsBytes, 0);

  if (groups.length === 0) {
    return (
      <div className="rounded-3xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#131922] p-10 text-center">
        <CopyCheck className="w-12 h-12 text-emerald-500 mx-auto mb-3" />
        <h2 className="text-xl font-bold mb-1">No duplicates remaining</h2>
        <p className="text-sm text-slate-600 dark:text-slate-400">
          All exact SHA-1 matches and similar photo bursts have been reviewed.
        </p>
      </div>
    );
  }

  return (
    <div className="flex flex-col gap-5">
      <div className="flex flex-wrap items-center justify-between gap-3">
        <div>
          <h2 className="text-xl font-bold tracking-tight">Duplicates &amp; Similar</h2>
          <p className="text-sm text-slate-500 dark:text-slate-400 tabular-nums">
            {groups.length} groups · Up to {formatBytes(totalSavings)} reclaimable
          </p>
        </div>
      </div>

      <div className="flex flex-col gap-4">
        {groups.map((group) => {
          const bestFile =
            group.files.find((f) => f.id === group.bestFileId) ?? group.files[0];

          return (
            <div
              key={group.id}
              className="rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#131922] p-4 sm:p-5"
            >
              <div className="flex flex-wrap items-center justify-between gap-3 mb-4">
                <div className="text-sm">
                  <span
                    className={`font-bold ${
                      group.isExact ? 'text-red-500' : 'text-blue-500'
                    }`}
                  >
                    {group.isExact ? 'Exact duplicate' : 'Similar photos'}
                  </span>
                  <span className="text-slate-500 dark:text-slate-400 tabular-nums">
                    {' '}
                    · {group.files.length} files · Save {formatBytes(group.potentialSavingsBytes)}
                  </span>
                </div>

                <button
                  type="button"
                  onClick={() => onKeepOneAndQueueRest(group, bestFile)}
                  className="min-h-[44px] px-4 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-semibold inline-flex items-center gap-2 transition-colors whitespace-nowrap"
                >
                  <Sparkles className="w-4 h-4" />
                  Keep best, queue rest
                </button>
              </div>

              <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-3">
                {group.files.map((file) => {
                  const isBest = file.id === group.bestFileId;
                  return (
                    <button
                      key={file.id}
                      type="button"
                      onClick={() => onKeepOneAndQueueRest(group, file)}
                      className={`text-left rounded-xl border overflow-hidden transition-colors bg-slate-50 dark:bg-[#0D1117] ${
                        isBest
                          ? 'border-emerald-500 ring-1 ring-emerald-500/30'
                          : 'border-slate-200 dark:border-slate-800 hover:border-slate-400'
                      }`}
                    >
                      <div className="relative h-36 bg-slate-900 flex items-center justify-center">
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
                        {isBest && (
                          <span className="absolute top-2 left-2 px-2 py-0.5 rounded-md bg-emerald-600 text-white text-[10px] font-bold tracking-wide">
                            BEST
                          </span>
                        )}
                      </div>
                      <div className="p-3">
                        <p className="text-xs font-semibold truncate">{file.name}</p>
                        <p className="text-[11px] text-slate-500 dark:text-slate-400 mt-0.5 tabular-nums">
                          {formatBytes(file.sizeBytes)}
                          {file.width && file.height ? ` · ${file.width}×${file.height}` : ''}
                        </p>
                        <p className="text-[11px] text-emerald-500 mt-1 font-medium">
                          Tap to keep only this file
                        </p>
                      </div>
                    </button>
                  );
                })}
              </div>
            </div>
          );
        })}
      </div>
    </div>
  );
}
