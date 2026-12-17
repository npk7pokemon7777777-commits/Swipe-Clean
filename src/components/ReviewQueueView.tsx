import { useState } from 'react';
import { Check, CheckCircle2, CloudUpload, FileText, FolderOpen, Trash2, X } from 'lucide-react';
import {
  formatBytes,
  type CloudAccountInfo,
  type CloudFolderNode,
  type CloudProvider,
  type ScannedFile,
} from '../domain/swipecleanLogic';
import { CloudFolderPickerModal } from './CloudFolderPickerModal';

interface ReviewQueueViewProps {
  queue: ScannedFile[];
  cloudQueue: ScannedFile[];
  activeCloudAccount: CloudAccountInfo | null;
  cloudFolderName: string;
  cloudFolders: CloudFolderNode[];
  deleteLocalAfterCloud: boolean;
  onUnqueue: (ids: string[]) => void;
  onConfirmDelete: (selected: ScannedFile[]) => void;
  onUnqueueCloud: (ids: string[]) => void;
  onConfirmUploadCloud: (files: ScannedFile[]) => void;
  onCreateCloudFolder: (provider: CloudProvider, name: string, parentId: string) => CloudFolderNode;
  onSelectCloudFolder: (provider: CloudProvider, folderId: string, pathLabel: string) => void;
  onOpenSettings: () => void;
}

export function ReviewQueueView({
  queue,
  cloudQueue,
  activeCloudAccount,
  cloudFolderName,
  cloudFolders,
  deleteLocalAfterCloud,
  onUnqueue,
  onConfirmDelete,
  onUnqueueCloud,
  onConfirmUploadCloud,
  onCreateCloudFolder,
  onSelectCloudFolder,
  onOpenSettings,
}: ReviewQueueViewProps) {
  const [deselectedIds, setDeselectedIds] = useState<Set<string>>(() => new Set());
  const [confirmOpen, setConfirmOpen] = useState(false);
  const [cloudConfirmOpen, setCloudConfirmOpen] = useState(false);
  const [folderPickerOpen, setFolderPickerOpen] = useState(false);

  const selected = queue.filter((f) => !deselectedIds.has(f.id));
  const selectedBytes = selected.reduce((sum, f) => sum + f.sizeBytes, 0);
  const allSelected = queue.length > 0 && selected.length === queue.length;
  const cloudBytes = cloudQueue.reduce((sum, f) => sum + f.sizeBytes, 0);
  const providerLabel = activeCloudAccount
    ? activeCloudAccount.provider === 'google'
      ? 'Google Drive'
      : 'Microsoft OneDrive'
    : null;

  const toggleItem = (id: string) => {
    setDeselectedIds((prev) => {
      const next = new Set(prev);
      if (next.has(id)) next.delete(id);
      else next.add(id);
      return next;
    });
  };

  if (queue.length === 0 && cloudQueue.length === 0) {
    return (
      <div className="rounded-3xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#131922] p-10 text-center">
        <CheckCircle2 className="w-12 h-12 text-emerald-500 mx-auto mb-3" />
        <h2 className="text-xl font-bold mb-1">Review queue is empty</h2>
        <p className="text-sm text-slate-600 dark:text-slate-400">
          Swipe left on files or tap Move to Cloud in any deck to queue them here for confirmation.
        </p>
      </div>
    );
  }

  return (
    <div className="flex flex-col gap-6">
      {cloudQueue.length > 0 && (
        <section className="rounded-2xl border border-sky-500/40 bg-white dark:bg-[#131922] p-5 flex flex-col gap-4">
          <div className="flex flex-wrap items-center justify-between gap-3">
            <div className="flex items-center gap-2.5">
              <div className="w-10 h-10 rounded-xl bg-sky-500/15 text-sky-500 flex items-center justify-center shrink-0">
                <CloudUpload className="w-5 h-5" />
              </div>
              <div>
                <h2 className="text-base font-bold tracking-tight tabular-nums">
                  Pending Cloud Moves ({cloudQueue.length} · {formatBytes(cloudBytes)})
                </h2>
                <p className="text-xs text-slate-500 dark:text-slate-400">
                  {activeCloudAccount
                    ? `Destination: ${providerLabel} (${activeCloudAccount.email}) · Folder: ${cloudFolderName}`
                    : 'Connect Google Drive or Microsoft OneDrive in Settings to upload'}
                </p>
              </div>
            </div>

            {activeCloudAccount ? (
              <div className="flex flex-wrap items-center gap-2">
                <button
                  type="button"
                  onClick={() => setFolderPickerOpen(true)}
                  className="min-h-[44px] px-3.5 rounded-xl border border-slate-300 dark:border-slate-700 text-xs font-semibold inline-flex items-center gap-1.5 hover:bg-slate-50 dark:hover:bg-slate-800 whitespace-nowrap"
                >
                  <FolderOpen className="w-4 h-4 text-sky-500" />
                  Change folder
                </button>
                <button
                  type="button"
                  onClick={() => setCloudConfirmOpen(true)}
                  className="min-h-[44px] px-4 rounded-xl bg-sky-600 hover:bg-sky-500 text-white text-xs font-semibold transition-colors whitespace-nowrap"
                >
                  Upload {cloudQueue.length} {cloudQueue.length === 1 ? 'file' : 'files'} to {providerLabel}
                </button>
              </div>
            ) : (
              <button
                type="button"
                onClick={onOpenSettings}
                className="min-h-[44px] px-4 rounded-xl bg-sky-600 hover:bg-sky-500 text-white text-xs font-semibold transition-colors whitespace-nowrap"
              >
                Open Settings to Connect
              </button>
            )}
          </div>

          <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-2.5">
            {cloudQueue.map((file) => (
              <div
                key={file.id}
                className="rounded-xl border border-slate-200 dark:border-slate-800 px-3 py-2.5 flex items-center justify-between gap-2 bg-slate-50/70 dark:bg-[#0D1117]"
              >
                <div className="min-w-0">
                  <p className="text-xs font-semibold truncate">{file.name}</p>
                  <p className="text-[11px] text-slate-500 dark:text-slate-400 tabular-nums">
                    {formatBytes(file.sizeBytes)} · {file.category}
                  </p>
                </div>
                <button
                  type="button"
                  onClick={() => onUnqueueCloud([file.id])}
                  aria-label={`Remove ${file.name} from cloud queue`}
                  className="min-h-[36px] min-w-[36px] rounded-lg hover:bg-slate-200 dark:hover:bg-slate-800 flex items-center justify-center text-slate-500 shrink-0"
                >
                  <X className="w-4 h-4" />
                </button>
              </div>
            ))}
          </div>
        </section>
      )}

      {queue.length > 0 && (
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
        </div>
      )}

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

      {cloudConfirmOpen && activeCloudAccount && (
        <div
          role="dialog"
          aria-modal="true"
          aria-label="Confirm upload to cloud drive"
          className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/80 backdrop-blur-sm p-4"
        >
          <div className="w-full max-w-md rounded-2xl bg-white dark:bg-[#131922] border border-slate-200 dark:border-slate-800 p-6 shadow-2xl">
            <h3 className="text-lg font-bold mb-2">
              Upload {cloudQueue.length} files ({formatBytes(cloudBytes)}) to {providerLabel}?
            </h3>
            <p className="text-sm text-slate-600 dark:text-slate-400 mb-6">
              {deleteLocalAfterCloud
                ? `Files upload to ${activeCloudAccount.email} in "${cloudFolderName}" and local copies move to the 30-day Recycle Bin.`
                : `Files upload to ${activeCloudAccount.email} in "${cloudFolderName}" and remain on your phone.`}
            </p>
            <div className="flex items-center justify-end gap-3">
              <button
                type="button"
                onClick={() => setCloudConfirmOpen(false)}
                className="min-h-[44px] px-4 rounded-xl border border-slate-300 dark:border-slate-700 text-sm font-semibold"
              >
                Cancel
              </button>
              <button
                type="button"
                onClick={() => {
                  onConfirmUploadCloud(cloudQueue);
                  setCloudConfirmOpen(false);
                }}
                className="min-h-[44px] px-5 rounded-xl bg-sky-600 hover:bg-sky-500 text-white text-sm font-semibold"
              >
                Upload &amp; Complete
              </button>
            </div>
          </div>
        </div>
      )}

      {folderPickerOpen && activeCloudAccount && (
        <CloudFolderPickerModal
          account={activeCloudAccount}
          folders={cloudFolders}
          onCreateFolder={(name, parentId) =>
            onCreateCloudFolder(activeCloudAccount.provider, name, parentId)
          }
          onSelectFolder={(folderId, pathLabel) =>
            onSelectCloudFolder(activeCloudAccount.provider, folderId, pathLabel)
          }
          onClose={() => setFolderPickerOpen(false)}
        />
      )}
    </div>
  );
}
