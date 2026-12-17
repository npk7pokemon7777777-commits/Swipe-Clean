import { useState } from 'react';
import { Check, ChevronRight, Folder, FolderPlus, X } from 'lucide-react';
import {
  buildCloudFolderPath,
  listCloudFoldersForParent,
  type CloudAccountInfo,
  type CloudFolderNode,
} from '../domain/swipecleanLogic';

interface CloudFolderPickerModalProps {
  account: CloudAccountInfo;
  folders: CloudFolderNode[];
  onCreateFolder: (name: string, parentId: string) => CloudFolderNode;
  onSelectFolder: (folderId: string, pathLabel: string) => void;
  onClose: () => void;
}

export function CloudFolderPickerModal({
  account,
  folders,
  onCreateFolder,
  onSelectFolder,
  onClose,
}: CloudFolderPickerModalProps) {
  const [currentParentId, setCurrentParentId] = useState('');
  const [newFolderOpen, setNewFolderOpen] = useState(false);
  const [newFolderName, setNewFolderName] = useState('');

  const rootLabel = account.provider === 'google' ? 'My Drive' : 'OneDrive';
  const providerLabel = account.provider === 'google' ? 'Google Drive' : 'Microsoft OneDrive';
  const children = listCloudFoldersForParent(folders, account.provider, currentParentId);
  const currentPath = buildCloudFolderPath(folders, account.provider, currentParentId);

  const breadcrumbs: CloudFolderNode[] = [];
  let cursor = currentParentId;
  const seen = new Set<string>();
  while (cursor && !seen.has(cursor)) {
    seen.add(cursor);
    const node = folders.find((f) => f.provider === account.provider && f.id === cursor);
    if (!node) break;
    breadcrumbs.unshift(node);
    cursor = node.parentId;
  }

  const handleCreate = (e: React.FormEvent) => {
    e.preventDefault();
    const trimmed = newFolderName.trim();
    if (!trimmed) return;
    const created = onCreateFolder(trimmed, currentParentId);
    setCurrentParentId(created.id);
    setNewFolderName('');
    setNewFolderOpen(false);
  };

  return (
    <div
      role="dialog"
      aria-modal="true"
      aria-label={`Choose ${providerLabel} destination folder`}
      className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/80 backdrop-blur-sm p-4"
    >
      <div className="w-full max-w-md rounded-2xl bg-white dark:bg-[#131922] border border-slate-200 dark:border-slate-800 shadow-2xl overflow-hidden flex flex-col max-h-[82vh]">
        <div className="px-5 py-4 border-b border-slate-200 dark:border-slate-800 flex items-center justify-between gap-3">
          <div className="min-w-0">
            <h3 className="text-base font-bold truncate">Choose {providerLabel} folder</h3>
            <p className="text-xs text-slate-500 dark:text-slate-400 truncate">{account.email}</p>
          </div>
          <div className="flex items-center gap-1 shrink-0">
            <button
              type="button"
              onClick={() => setNewFolderOpen((v) => !v)}
              aria-label="New cloud folder"
              className="min-h-[38px] min-w-[38px] rounded-xl hover:bg-slate-100 dark:hover:bg-slate-800 flex items-center justify-center text-sky-500"
            >
              <FolderPlus className="w-5 h-5" />
            </button>
            <button
              type="button"
              onClick={onClose}
              aria-label="Close folder picker"
              className="min-h-[38px] min-w-[38px] rounded-xl hover:bg-slate-100 dark:hover:bg-slate-800 flex items-center justify-center text-slate-500"
            >
              <X className="w-5 h-5" />
            </button>
          </div>
        </div>

        {/* Breadcrumb bar */}
        <div className="px-5 py-2.5 border-b border-slate-200 dark:border-slate-800 flex items-center gap-1 flex-wrap text-xs">
          <button
            type="button"
            onClick={() => setCurrentParentId('')}
            className={`px-2 py-1 rounded-lg font-semibold ${
              currentParentId === ''
                ? 'bg-sky-500/15 text-sky-500'
                : 'text-slate-600 dark:text-slate-400 hover:bg-slate-100 dark:hover:bg-slate-800'
            }`}
          >
            {rootLabel}
          </button>
          {breadcrumbs.map((crumb, idx) => (
            <div key={crumb.id} className="flex items-center gap-1">
              <ChevronRight className="w-3.5 h-3.5 text-slate-400" />
              <button
                type="button"
                onClick={() => setCurrentParentId(crumb.id)}
                className={`px-2 py-1 rounded-lg font-semibold ${
                  idx === breadcrumbs.length - 1
                    ? 'bg-sky-500/15 text-sky-500'
                    : 'text-slate-600 dark:text-slate-400 hover:bg-slate-100 dark:hover:bg-slate-800'
                }`}
              >
                {crumb.name}
              </button>
            </div>
          ))}
        </div>

        {newFolderOpen && (
          <form
            onSubmit={handleCreate}
            className="px-5 py-3 bg-slate-50 dark:bg-[#0D1117] border-b border-slate-200 dark:border-slate-800 flex items-center gap-2"
          >
            <input
              type="text"
              value={newFolderName}
              onChange={(e) => setNewFolderName(e.target.value)}
              placeholder="New folder name..."
              aria-label="New folder name"
              className="flex-1 min-h-[40px] rounded-xl border border-slate-300 dark:border-slate-700 bg-white dark:bg-[#131922] px-3 text-xs"
            />
            <button
              type="submit"
              className="min-h-[40px] px-3.5 rounded-xl bg-sky-600 hover:bg-sky-500 text-white text-xs font-semibold"
            >
              Create
            </button>
          </form>
        )}

        {/* Folder list */}
        <div className="flex-1 overflow-y-auto divide-y divide-slate-200 dark:divide-slate-800">
          {children.length === 0 ? (
            <div className="p-8 text-center text-xs text-slate-500 dark:text-slate-400">
              No subfolders here. Tap &ldquo;Use this folder&rdquo; or create a new folder above.
            </div>
          ) : (
            children.map((folder) => {
              const folderPath = buildCloudFolderPath(folders, account.provider, folder.id);
              return (
                <div
                  key={folder.id}
                  className="px-5 py-3 flex items-center justify-between gap-3 hover:bg-slate-50 dark:hover:bg-slate-800/40"
                >
                  <button
                    type="button"
                    onClick={() => setCurrentParentId(folder.id)}
                    className="flex items-center gap-3 min-w-0 flex-1 text-left"
                  >
                    <Folder className="w-5 h-5 text-sky-500 shrink-0" />
                    <span className="text-sm font-medium truncate">{folder.name}</span>
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      onSelectFolder(folder.id, folderPath);
                      onClose();
                    }}
                    className="min-h-[36px] px-3 rounded-lg text-xs font-semibold text-sky-500 hover:bg-sky-500/10 shrink-0"
                  >
                    Select
                  </button>
                </div>
              );
            })
          )}
        </div>

        <div className="px-5 py-4 border-t border-slate-200 dark:border-slate-800 flex flex-col gap-3 bg-slate-50/70 dark:bg-[#0D1117]">
          <p className="text-xs text-slate-500 dark:text-slate-400 truncate">
            Destination: <span className="font-semibold text-slate-900 dark:text-white">{currentPath}</span>
          </p>
          <div className="flex items-center justify-end gap-2">
            <button
              type="button"
              onClick={onClose}
              className="min-h-[42px] px-4 rounded-xl border border-slate-300 dark:border-slate-700 text-xs font-semibold"
            >
              Cancel
            </button>
            <button
              type="button"
              onClick={() => {
                onSelectFolder(currentParentId, currentPath);
                onClose();
              }}
              className="min-h-[42px] px-4 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-semibold inline-flex items-center gap-1.5"
            >
              <Check className="w-4 h-4" />
              Use this folder
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}
