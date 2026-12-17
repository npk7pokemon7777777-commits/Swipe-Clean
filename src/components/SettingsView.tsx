import { useState } from 'react';
import { Cloud, FolderOpen, HardDrive } from 'lucide-react';
import {
  formatBytes,
  type CloudAccountInfo,
  type CloudFolderNode,
  type CloudProvider,
  type SortOption,
} from '../domain/swipecleanLogic';
import { CloudFolderPickerModal } from './CloudFolderPickerModal';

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
  cloudAccounts: CloudAccountInfo[];
  activeCloudProvider: CloudProvider | null;
  cloudFolderName: string;
  googleFolderName: string;
  oneDriveFolderName: string;
  cloudFolders: CloudFolderNode[];
  deleteLocalAfterCloud: boolean;
  onConnectCloud: (provider: CloudProvider, email: string) => void;
  onDisconnectCloud: (provider: CloudProvider) => void;
  onChangeActiveCloud: (provider: CloudProvider) => void;
  onChangeCloudFolder: (name: string) => void;
  onCreateCloudFolder: (provider: CloudProvider, name: string, parentId: string) => CloudFolderNode;
  onSelectCloudFolder: (provider: CloudProvider, folderId: string, pathLabel: string) => void;
  onToggleDeleteAfterCloud: () => void;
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
  cloudAccounts,
  activeCloudProvider,
  cloudFolderName,
  googleFolderName,
  oneDriveFolderName,
  cloudFolders,
  deleteLocalAfterCloud,
  onConnectCloud,
  onDisconnectCloud,
  onChangeActiveCloud,
  onChangeCloudFolder,
  onCreateCloudFolder,
  onSelectCloudFolder,
  onToggleDeleteAfterCloud,
  onChangeTheme,
  onChangeDefaultSort,
  onChangeRetentionDays,
  onToggleHaptics,
  onResetKeptFiles,
  onClearBin,
  onShowOnboarding,
}: SettingsViewProps) {
  const [connectingProvider, setConnectingProvider] = useState<CloudProvider | null>(null);
  const [pickingFolderFor, setPickingFolderFor] = useState<CloudProvider | null>(null);
  const [emailInput, setEmailInput] = useState('');
  const [emailError, setEmailError] = useState<string | null>(null);

  const googleAccount = cloudAccounts.find((a) => a.provider === 'google') ?? null;
  const microsoftAccount = cloudAccounts.find((a) => a.provider === 'microsoft') ?? null;
  const effectiveActive =
    cloudAccounts.find((a) => a.provider === activeCloudProvider)?.provider ??
    cloudAccounts[0]?.provider ??
    null;
  const activeAccount =
    effectiveActive === 'microsoft'
      ? microsoftAccount
      : effectiveActive === 'google'
        ? googleAccount
        : null;
  const pickingAccount =
    pickingFolderFor === 'google'
      ? googleAccount
      : pickingFolderFor === 'microsoft'
        ? microsoftAccount
        : null;

  const openConnectForm = (provider: CloudProvider) => {
    setConnectingProvider(provider);
    setEmailInput('');
    setEmailError(null);
  };

  const submitConnect = (e: React.FormEvent) => {
    e.preventDefault();
    if (!connectingProvider) return;
    const trimmed = emailInput.trim();
    if (!trimmed || !trimmed.includes('@')) {
      setEmailError('Please enter a valid account email address.');
      return;
    }
    onConnectCloud(connectingProvider, trimmed);
    setConnectingProvider(null);
    setEmailInput('');
    setEmailError(null);
  };

  return (
    <div className="flex flex-col gap-6 max-w-2xl">
      <div>
        <h2 className="text-xl font-bold tracking-tight">Settings</h2>
        <p className="text-sm text-slate-500 dark:text-slate-400">
          Customize theme, optional cloud drives, swipe behavior, bin retention, and local memory.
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

      {/* Optional Cloud Accounts */}
      <section className="rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#131922] divide-y divide-slate-200 dark:divide-slate-800">
        <div className="p-5">
          <h3 className="text-sm font-bold">Cloud Accounts (Optional)</h3>
          <p className="text-xs text-slate-500 dark:text-slate-400 mt-0.5">
            Sign in to Google Drive and/or Microsoft OneDrive to enable the Move to Cloud button while swiping.
          </p>
        </div>

        {/* Google Drive Row */}
        <div className="p-5 flex flex-wrap items-center justify-between gap-4">
          <div className="flex items-center gap-3 min-w-0">
            <div className="w-10 h-10 rounded-xl bg-blue-500/10 text-blue-500 flex items-center justify-center shrink-0">
              <HardDrive className="w-5 h-5" />
            </div>
            <div className="min-w-0">
              <div className="flex items-center gap-2">
                <p className="text-sm font-semibold">Google Drive</p>
                {googleAccount && effectiveActive === 'google' && (
                  <span className="text-[11px] font-bold text-emerald-500">Active</span>
                )}
              </div>
              <p className="text-xs text-slate-500 dark:text-slate-400 truncate">
                {googleAccount ? `${googleAccount.email} · ${googleFolderName}` : 'Not connected'}
              </p>
            </div>
          </div>
          {googleAccount ? (
            <div className="flex items-center gap-2">
              <button
                type="button"
                onClick={() => setPickingFolderFor('google')}
                className="min-h-[44px] px-3 rounded-xl border border-slate-300 dark:border-slate-700 text-xs font-semibold inline-flex items-center gap-1.5 hover:bg-slate-50 dark:hover:bg-slate-800"
              >
                <FolderOpen className="w-3.5 h-3.5 text-sky-500" />
                Choose folder
              </button>
              <button
                type="button"
                onClick={() => onDisconnectCloud('google')}
                className="min-h-[44px] px-4 rounded-xl border border-slate-300 dark:border-slate-700 text-xs font-semibold hover:bg-slate-50 dark:hover:bg-slate-800"
              >
                Disconnect Google Drive
              </button>
            </div>
          ) : (
            <button
              type="button"
              onClick={() => openConnectForm('google')}
              className="min-h-[44px] px-4 rounded-xl bg-blue-600 hover:bg-blue-500 text-white text-xs font-semibold transition-colors"
            >
              Connect Google Drive
            </button>
          )}
        </div>

        {/* Microsoft OneDrive Row */}
        <div className="p-5 flex flex-wrap items-center justify-between gap-4">
          <div className="flex items-center gap-3 min-w-0">
            <div className="w-10 h-10 rounded-xl bg-sky-500/10 text-sky-500 flex items-center justify-center shrink-0">
              <Cloud className="w-5 h-5" />
            </div>
            <div className="min-w-0">
              <div className="flex items-center gap-2">
                <p className="text-sm font-semibold">Microsoft OneDrive</p>
                {microsoftAccount && effectiveActive === 'microsoft' && (
                  <span className="text-[11px] font-bold text-emerald-500">Active</span>
                )}
              </div>
              <p className="text-xs text-slate-500 dark:text-slate-400 truncate">
                {microsoftAccount ? `${microsoftAccount.email} · ${oneDriveFolderName}` : 'Not connected'}
              </p>
            </div>
          </div>
          {microsoftAccount ? (
            <div className="flex items-center gap-2">
              <button
                type="button"
                onClick={() => setPickingFolderFor('microsoft')}
                className="min-h-[44px] px-3 rounded-xl border border-slate-300 dark:border-slate-700 text-xs font-semibold inline-flex items-center gap-1.5 hover:bg-slate-50 dark:hover:bg-slate-800"
              >
                <FolderOpen className="w-3.5 h-3.5 text-sky-500" />
                Choose folder
              </button>
              <button
                type="button"
                onClick={() => onDisconnectCloud('microsoft')}
                className="min-h-[44px] px-4 rounded-xl border border-slate-300 dark:border-slate-700 text-xs font-semibold hover:bg-slate-50 dark:hover:bg-slate-800"
              >
                Disconnect Microsoft OneDrive
              </button>
            </div>
          ) : (
            <button
              type="button"
              onClick={() => openConnectForm('microsoft')}
              className="min-h-[44px] px-4 rounded-xl bg-sky-600 hover:bg-sky-500 text-white text-xs font-semibold transition-colors"
            >
              Connect Microsoft OneDrive
            </button>
          )}
        </div>

        {/* Inline sign-in prompt */}
        {connectingProvider && (
          <form onSubmit={submitConnect} className="p-5 bg-slate-50 dark:bg-[#0D1117] flex flex-col gap-3">
            <label htmlFor="cloud-account-email" className="text-xs font-semibold">
              {connectingProvider === 'google'
                ? 'Google Drive account email'
                : 'Microsoft OneDrive account email'}
            </label>
            <div className="flex flex-wrap items-center gap-2">
              <input
                id="cloud-account-email"
                type="email"
                value={emailInput}
                onChange={(e) => {
                  setEmailInput(e.target.value);
                  setEmailError(null);
                }}
                placeholder={
                  connectingProvider === 'google' ? 'you@gmail.com' : 'you@outlook.com'
                }
                className="flex-1 min-w-[200px] min-h-[44px] rounded-xl border border-slate-300 dark:border-slate-700 bg-white dark:bg-[#131922] px-3 text-sm"
              />
              <button
                type="button"
                onClick={() => setConnectingProvider(null)}
                className="min-h-[44px] px-4 rounded-xl border border-slate-300 dark:border-slate-700 text-xs font-semibold"
              >
                Cancel
              </button>
              <button
                type="submit"
                className="min-h-[44px] px-4 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-semibold"
              >
                Confirm Sign-in
              </button>
            </div>
            {emailError && (
              <p className="text-xs text-red-500 font-medium">{emailError}</p>
            )}
          </form>
        )}

        {/* Active destination selector when both accounts are signed in */}
        {googleAccount && microsoftAccount && (
          <div className="p-5 flex flex-col gap-2.5">
            <p className="text-sm font-semibold">Active Move-to-Cloud destination</p>
            <div className="grid grid-cols-2 gap-2 p-1 rounded-xl bg-slate-100 dark:bg-[#0D1117]">
              <button
                type="button"
                onClick={() => onChangeActiveCloud('google')}
                className={`min-h-[42px] rounded-lg text-xs font-semibold transition-colors ${
                  effectiveActive === 'google'
                    ? 'bg-white dark:bg-slate-800 text-slate-900 dark:text-white shadow-sm'
                    : 'text-slate-600 dark:text-slate-400'
                }`}
              >
                Google Drive
              </button>
              <button
                type="button"
                onClick={() => onChangeActiveCloud('microsoft')}
                className={`min-h-[42px] rounded-lg text-xs font-semibold transition-colors ${
                  effectiveActive === 'microsoft'
                    ? 'bg-white dark:bg-slate-800 text-slate-900 dark:text-white shadow-sm'
                    : 'text-slate-600 dark:text-slate-400'
                }`}
              >
                Microsoft OneDrive
              </button>
            </div>
          </div>
        )}

        {/* Backup folder & post-upload cleanup */}
        <div className="p-5 flex flex-wrap items-center justify-between gap-4">
          <div className="min-w-0">
            <label htmlFor="cloud-folder-input" className="text-sm font-semibold block">
              Cloud backup folder
            </label>
            <p className="text-xs text-slate-500 dark:text-slate-400 truncate">
              {activeAccount
                ? activeAccount.provider === 'google'
                  ? googleFolderName
                  : oneDriveFolderName
                : 'Folder name created in Drive / OneDrive'}
            </p>
          </div>
          {activeAccount ? (
            <button
              type="button"
              onClick={() => setPickingFolderFor(activeAccount.provider)}
              className="min-h-[44px] px-4 rounded-xl bg-sky-600 hover:bg-sky-500 text-white text-xs font-semibold inline-flex items-center gap-2 transition-colors"
            >
              <FolderOpen className="w-4 h-4" />
              Browse Drive Folders
            </button>
          ) : (
            <input
              id="cloud-folder-input"
              type="text"
              value={cloudFolderName}
              onChange={(e) => onChangeCloudFolder(e.target.value)}
              className="min-h-[44px] w-48 rounded-xl border border-slate-200 dark:border-slate-700 bg-slate-50 dark:bg-[#0D1117] px-3 text-xs font-semibold"
            />
          )}
        </div>

        <div className="p-5 flex items-center justify-between gap-4">
          <div>
            <p className="text-sm font-semibold">Move local file to bin after upload</p>
            <p className="text-xs text-slate-500 dark:text-slate-400">
              Frees device space automatically once upload completes
            </p>
          </div>
          <button
            type="button"
            role="switch"
            aria-checked={deleteLocalAfterCloud}
            aria-label="Toggle move local file to bin after cloud upload"
            onClick={onToggleDeleteAfterCloud}
            className={`min-h-[44px] px-4 rounded-xl text-xs font-semibold transition-colors ${
              deleteLocalAfterCloud
                ? 'bg-emerald-600 text-white'
                : 'bg-slate-200 dark:bg-slate-800 text-slate-700 dark:text-slate-300'
            }`}
          >
            {deleteLocalAfterCloud ? 'On' : 'Off'}
          </button>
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
          Android 15 (API 35) · Offline-first with optional cloud backup · Lifetime space freed: {formatBytes(freedBytes)} across {deletedCount} files
        </p>
      </div>

      {pickingAccount && (
        <CloudFolderPickerModal
          account={pickingAccount}
          folders={cloudFolders}
          onCreateFolder={(name, parentId) =>
            onCreateCloudFolder(pickingAccount.provider, name, parentId)
          }
          onSelectFolder={(folderId, pathLabel) =>
            onSelectCloudFolder(pickingAccount.provider, folderId, pathLabel)
          }
          onClose={() => setPickingFolderFor(null)}
        />
      )}
    </div>
  );
}
