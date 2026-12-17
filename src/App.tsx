import { useEffect, useMemo, useState } from 'react';
import {
  Calendar,
  ChevronRight,
  Copy,
  FolderOpen,
  Home,
  Layers,
  ListChecks,
  Settings,
  Trash2,
} from 'lucide-react';
import { INITIAL_RECYCLE_BIN, INITIAL_SAMPLE_FILES } from './data/sampleFiles';
import {
  DEFAULT_CLOUD_FOLDERS,
  findDuplicateGroups,
  formatBytes,
  groupFilesByMonth,
  partitionRecycleBin,
  type CloudAccountInfo,
  type CloudFolderNode,
  type CloudProvider,
  type DuplicateGroup,
  type MediaCategory,
  type RecycleBinEntry,
  type ScannedFile,
  type SortOption,
  type SwipeAction,
  type SwipeHistoryItem,
} from './domain/swipecleanLogic';
import { ApkGuideModal } from './components/ApkGuideModal';
import { DuplicatesView } from './components/DuplicatesView';
import { OnboardingModal } from './components/OnboardingModal';
import { RecycleBinView } from './components/RecycleBinView';
import { ReviewQueueView } from './components/ReviewQueueView';
import { SettingsView, type ThemeChoice } from './components/SettingsView';
import { SwipeDeckView } from './components/SwipeDeckView';

type TabKey = 'home' | 'review' | 'duplicates' | 'bin' | 'settings';
type HomeSectionKey = 'media' | 'apps' | 'monthly';

interface PersistedState {
  keptIds: string[];
  pendingIds: string[];
  cloudQueueIds: string[];
  cloudAccounts: CloudAccountInfo[];
  activeCloudProvider: CloudProvider | null;
  cloudFolderName: string;
  googleFolderId: string;
  googleFolderName: string;
  oneDriveFolderId: string;
  oneDriveFolderName: string;
  cloudFolders: CloudFolderNode[];
  deleteLocalAfterCloud: boolean;
  deletedIds: string[];
  recycleBin: RecycleBinEntry[];
  freedBytes: number;
  deletedCount: number;
  themeChoice: ThemeChoice;
  defaultSort: SortOption;
  retentionDays: number;
  hapticsEnabled: boolean;
  onboardingCompleted: boolean;
}

const STORAGE_KEY = 'swipeclean_companion_v1';

function loadInitialState(): PersistedState {
  const autostart =
    typeof window !== 'undefined' &&
    new URLSearchParams(window.location.search).get('autostart') === '1';

  const fallback: PersistedState = {
    keptIds: [],
    pendingIds: [],
    cloudQueueIds: [],
    cloudAccounts: [],
    activeCloudProvider: null,
    cloudFolderName: 'SwipeClean Backup',
    googleFolderId: 'g_backup',
    googleFolderName: 'My Drive / SwipeClean Backup',
    oneDriveFolderId: 'm_backup',
    oneDriveFolderName: 'OneDrive / SwipeClean Backup',
    cloudFolders: DEFAULT_CLOUD_FOLDERS,
    deleteLocalAfterCloud: true,
    deletedIds: [],
    recycleBin: INITIAL_RECYCLE_BIN,
    freedBytes: 0,
    deletedCount: 0,
    themeChoice: 'dark',
    defaultSort: 'largestFirst',
    retentionDays: 30,
    hapticsEnabled: true,
    onboardingCompleted: autostart,
  };

  try {
    const raw = localStorage.getItem(STORAGE_KEY);
    if (!raw) return fallback;
    const parsed = JSON.parse(raw) as Partial<PersistedState>;
    const retention = parsed.retentionDays ?? 30;
    const purged = partitionRecycleBin(parsed.recycleBin ?? INITIAL_RECYCLE_BIN, Date.now(), retention);
    return {
      ...fallback,
      ...parsed,
      cloudQueueIds: parsed.cloudQueueIds ?? [],
      cloudAccounts: parsed.cloudAccounts ?? [],
      activeCloudProvider: parsed.activeCloudProvider ?? null,
      cloudFolderName: parsed.cloudFolderName ?? 'SwipeClean Backup',
      googleFolderId: parsed.googleFolderId ?? 'g_backup',
      googleFolderName: parsed.googleFolderName ?? 'My Drive / SwipeClean Backup',
      oneDriveFolderId: parsed.oneDriveFolderId ?? 'm_backup',
      oneDriveFolderName: parsed.oneDriveFolderName ?? 'OneDrive / SwipeClean Backup',
      cloudFolders: parsed.cloudFolders ?? DEFAULT_CLOUD_FOLDERS,
      deleteLocalAfterCloud: parsed.deleteLocalAfterCloud ?? true,
      recycleBin: purged.active,
      onboardingCompleted: autostart ? true : Boolean(parsed.onboardingCompleted),
    };
  } catch {
    return fallback;
  }
}

export default function App() {
  const [persisted, setPersisted] = useState<PersistedState>(loadInitialState);
  const [activeTab, setActiveTab] = useState<TabKey>('home');
  const [homeSection, setHomeSection] = useState<HomeSectionKey>('media');
  const [openDeck, setOpenDeck] = useState<{ title: string; fileIds: string[] } | null>(null);
  const [apkGuideOpen, setApkGuideOpen] = useState(false);

  useEffect(() => {
    try {
      localStorage.setItem(STORAGE_KEY, JSON.stringify(persisted));
    } catch {
      // Ignore storage quota errors
    }
  }, [persisted]);

  useEffect(() => {
    const applyTheme = () => {
      const prefersDark = window.matchMedia('(prefers-color-scheme: dark)').matches;
      const shouldBeDark =
        persisted.themeChoice === 'dark' ||
        (persisted.themeChoice === 'system' && prefersDark);
      document.documentElement.classList.toggle('dark', shouldBeDark);
    };
    applyTheme();
    const mql = window.matchMedia('(prefers-color-scheme: dark)');
    mql.addEventListener('change', applyTheme);
    return () => mql.removeEventListener('change', applyTheme);
  }, [persisted.themeChoice]);

  const keptSet = useMemo(() => new Set(persisted.keptIds), [persisted.keptIds]);
  const pendingSet = useMemo(() => new Set(persisted.pendingIds), [persisted.pendingIds]);
  const cloudSet = useMemo(() => new Set(persisted.cloudQueueIds), [persisted.cloudQueueIds]);
  const deletedSet = useMemo(() => new Set(persisted.deletedIds), [persisted.deletedIds]);

  const activeFiles = useMemo(
    () => INITIAL_SAMPLE_FILES.filter((f) => !deletedSet.has(f.id)),
    [deletedSet],
  );

  const pendingFiles = useMemo(
    () => activeFiles.filter((f) => pendingSet.has(f.id)),
    [activeFiles, pendingSet],
  );
  const cloudFiles = useMemo(
    () => activeFiles.filter((f) => cloudSet.has(f.id)),
    [activeFiles, cloudSet],
  );
  const pendingBytes = pendingFiles.reduce((sum, f) => sum + f.sizeBytes, 0);

  const activeCloudAccount = useMemo(() => {
    if (persisted.cloudAccounts.length === 0) return null;
    if (persisted.activeCloudProvider) {
      const match = persisted.cloudAccounts.find((a) => a.provider === persisted.activeCloudProvider);
      if (match) return match;
    }
    return persisted.cloudAccounts[0];
  }, [persisted.cloudAccounts, persisted.activeCloudProvider]);

  const activeCloudLabel = activeCloudAccount
    ? activeCloudAccount.provider === 'google'
      ? 'Google Drive'
      : 'OneDrive'
    : null;
  const activeCloudFolderLabel = activeCloudAccount
    ? activeCloudAccount.provider === 'google'
      ? persisted.googleFolderName
      : persisted.oneDriveFolderName
    : persisted.cloudFolderName;

  const mediaGroups = useMemo(() => {
    const categories: MediaCategory[] = ['Photos', 'Videos', 'Audio', 'Documents', 'Downloads', 'Others'];
    return categories
      .map((cat) => {
        const files = activeFiles.filter((f) => f.category === cat);
        const reviewed = files.filter(
          (f) => keptSet.has(f.id) || pendingSet.has(f.id) || cloudSet.has(f.id),
        ).length;
        return {
          id: `media_${cat}`,
          title: cat,
          subtitle: `${files.length} files`,
          files,
          reviewed,
          totalSizeBytes: files.reduce((s, f) => s + f.sizeBytes, 0),
        };
      })
      .filter((g) => g.files.length > 0);
  }, [activeFiles, keptSet, pendingSet, cloudSet]);

  const appGroups = useMemo(() => {
    const map = new Map<string, ScannedFile[]>();
    for (const file of activeFiles) {
      const list = map.get(file.appSource) ?? [];
      list.push(file);
      map.set(file.appSource, list);
    }
    return Array.from(map.entries())
      .map(([app, files]) => ({
        id: `app_${app}`,
        title: app,
        subtitle: `${files.length} files`,
        files,
        reviewed: files.filter(
          (f) => keptSet.has(f.id) || pendingSet.has(f.id) || cloudSet.has(f.id),
        ).length,
        totalSizeBytes: files.reduce((s, f) => s + f.sizeBytes, 0),
      }))
      .sort((a, b) => b.totalSizeBytes - a.totalSizeBytes);
  }, [activeFiles, keptSet, pendingSet, cloudSet]);

  const monthGroups = useMemo(() => {
    return groupFilesByMonth(activeFiles).map((bucket) => ({
      id: `month_${bucket.key}`,
      title: bucket.label,
      subtitle: `${bucket.files.length} files`,
      files: bucket.files,
      reviewed: bucket.files.filter(
        (f) => keptSet.has(f.id) || pendingSet.has(f.id) || cloudSet.has(f.id),
      ).length,
      totalSizeBytes: bucket.totalSizeBytes,
    }));
  }, [activeFiles, keptSet, pendingSet, cloudSet]);

  const duplicateGroups = useMemo(() => {
    const unreviewed = activeFiles.filter(
      (f) => !keptSet.has(f.id) && !pendingSet.has(f.id) && !cloudSet.has(f.id),
    );
    return findDuplicateGroups(unreviewed);
  }, [activeFiles, keptSet, pendingSet, cloudSet]);

  const currentGroups =
    homeSection === 'media' ? mediaGroups : homeSection === 'apps' ? appGroups : monthGroups;

  const handleSwipe = (file: ScannedFile, action: SwipeAction) => {
    if (action === 'keep') {
      setPersisted((prev) => ({
        ...prev,
        keptIds: prev.keptIds.includes(file.id) ? prev.keptIds : [...prev.keptIds, file.id],
      }));
    } else if (action === 'delete') {
      setPersisted((prev) => ({
        ...prev,
        pendingIds: prev.pendingIds.includes(file.id)
          ? prev.pendingIds
          : [...prev.pendingIds, file.id],
      }));
    } else if (action === 'cloud') {
      setPersisted((prev) => ({
        ...prev,
        cloudQueueIds: prev.cloudQueueIds.includes(file.id)
          ? prev.cloudQueueIds
          : [...prev.cloudQueueIds, file.id],
      }));
    }
  };

  const handleUndo = (item: SwipeHistoryItem) => {
    if (item.action === 'keep') {
      setPersisted((prev) => ({
        ...prev,
        keptIds: prev.keptIds.filter((id) => id !== item.file.id),
      }));
    } else if (item.action === 'delete') {
      setPersisted((prev) => ({
        ...prev,
        pendingIds: prev.pendingIds.filter((id) => id !== item.file.id),
      }));
    } else if (item.action === 'cloud') {
      setPersisted((prev) => ({
        ...prev,
        cloudQueueIds: prev.cloudQueueIds.filter((id) => id !== item.file.id),
      }));
    }
  };

  const handleUnqueue = (ids: string[]) => {
    const removeSet = new Set(ids);
    setPersisted((prev) => ({
      ...prev,
      pendingIds: prev.pendingIds.filter((id) => !removeSet.has(id)),
    }));
  };

  const handleUnqueueCloud = (ids: string[]) => {
    const removeSet = new Set(ids);
    setPersisted((prev) => ({
      ...prev,
      cloudQueueIds: prev.cloudQueueIds.filter((id) => !removeSet.has(id)),
    }));
  };

  const handleConfirmDelete = (selected: ScannedFile[]) => {
    const now = Date.now();
    const selectedIds = new Set(selected.map((f) => f.id));
    const addedBytes = selected.reduce((sum, f) => sum + f.sizeBytes, 0);
    const newEntries: RecycleBinEntry[] = selected.map((f) => ({
      id: f.id,
      file: f,
      deletedAtMs: now,
      retentionDays: persisted.retentionDays,
    }));

    setPersisted((prev) => ({
      ...prev,
      pendingIds: prev.pendingIds.filter((id) => !selectedIds.has(id)),
      deletedIds: [...prev.deletedIds, ...selected.map((f) => f.id)],
      recycleBin: [...newEntries, ...prev.recycleBin],
      freedBytes: prev.freedBytes + addedBytes,
      deletedCount: prev.deletedCount + selected.length,
    }));
  };

  const handleConfirmUploadCloud = (files: ScannedFile[]) => {
    const now = Date.now();
    const uploadedIds = new Set(files.map((f) => f.id));
    const addedBytes = files.reduce((sum, f) => sum + f.sizeBytes, 0);

    setPersisted((prev) => {
      if (prev.deleteLocalAfterCloud) {
        const newEntries: RecycleBinEntry[] = files.map((f) => ({
          id: f.id,
          file: f,
          deletedAtMs: now,
          retentionDays: prev.retentionDays,
        }));
        return {
          ...prev,
          cloudQueueIds: prev.cloudQueueIds.filter((id) => !uploadedIds.has(id)),
          deletedIds: [...prev.deletedIds, ...files.map((f) => f.id)],
          recycleBin: [...newEntries, ...prev.recycleBin],
          freedBytes: prev.freedBytes + addedBytes,
          deletedCount: prev.deletedCount + files.length,
        };
      }
      return {
        ...prev,
        cloudQueueIds: prev.cloudQueueIds.filter((id) => !uploadedIds.has(id)),
        keptIds: Array.from(new Set([...prev.keptIds, ...files.map((f) => f.id)])),
      };
    });
  };

  const handleConnectCloud = (provider: CloudProvider, email: string) => {
    const newAcct: CloudAccountInfo = {
      provider,
      email,
      displayName: email.split('@')[0] || email,
      connectedAtMs: Date.now(),
    };
    setPersisted((prev) => {
      const others = prev.cloudAccounts.filter((a) => a.provider !== provider);
      const nextAccounts = [...others, newAcct];
      const nextActive = prev.activeCloudProvider ?? provider;
      return {
        ...prev,
        cloudAccounts: nextAccounts,
        activeCloudProvider: nextActive,
      };
    });
  };

  const handleDisconnectCloud = (provider: CloudProvider) => {
    setPersisted((prev) => {
      const nextAccounts = prev.cloudAccounts.filter((a) => a.provider !== provider);
      const nextActive =
        prev.activeCloudProvider === provider
          ? nextAccounts[0]?.provider ?? null
          : prev.activeCloudProvider;
      return {
        ...prev,
        cloudAccounts: nextAccounts,
        activeCloudProvider: nextActive,
      };
    });
  };

  const handleCreateCloudFolder = (
    provider: CloudProvider,
    name: string,
    parentId: string,
  ): CloudFolderNode => {
    const newFolder: CloudFolderNode = {
      id: `${provider}_${Date.now()}_${Math.random().toString(36).slice(2, 6)}`,
      name,
      parentId,
      provider,
    };
    setPersisted((prev) => ({
      ...prev,
      cloudFolders: [...prev.cloudFolders, newFolder],
    }));
    return newFolder;
  };

  const handleSelectCloudFolder = (
    provider: CloudProvider,
    _folderId: string,
    pathLabel: string,
  ) => {
    setPersisted((prev) =>
      provider === 'google'
        ? {
            ...prev,
            googleFolderId: _folderId,
            googleFolderName: pathLabel,
            cloudFolderName: pathLabel,
          }
        : {
            ...prev,
            oneDriveFolderId: _folderId,
            oneDriveFolderName: pathLabel,
            cloudFolderName: pathLabel,
          },
    );
  };

  const handleKeepDuplicateBest = (group: DuplicateGroup, chosenBest: ScannedFile) => {
    const toQueue = group.files.filter((f) => f.id !== chosenBest.id).map((f) => f.id);
    setPersisted((prev) => ({
      ...prev,
      keptIds: prev.keptIds.includes(chosenBest.id)
        ? prev.keptIds
        : [...prev.keptIds, chosenBest.id],
      pendingIds: Array.from(new Set([...prev.pendingIds, ...toQueue])),
    }));
  };

  const handleRestoreBinEntry = (entry: RecycleBinEntry) => {
    setPersisted((prev) => ({
      ...prev,
      deletedIds: prev.deletedIds.filter((id) => id !== entry.id),
      recycleBin: prev.recycleBin.filter((e) => e.id !== entry.id),
      freedBytes: Math.max(0, prev.freedBytes - entry.file.sizeBytes),
      deletedCount: Math.max(0, prev.deletedCount - 1),
    }));
  };

  const handleDeleteBinForever = (entry: RecycleBinEntry) => {
    setPersisted((prev) => ({
      ...prev,
      recycleBin: prev.recycleBin.filter((e) => e.id !== entry.id),
    }));
  };

  const totalStorageBytes = 128 * 1024 * 1024 * 1024;
  const baseUsedBytes = 94.6 * 1024 * 1024 * 1024;
  const currentUsedBytes = Math.max(0, baseUsedBytes - persisted.freedBytes);
  const usedRatioPct = Math.round((currentUsedBytes / totalStorageBytes) * 100);

  const deckSourceFiles = useMemo(() => {
    if (!openDeck) return [];
    const idSet = new Set(openDeck.fileIds);
    return activeFiles.filter((f) => idSet.has(f.id));
  }, [openDeck, activeFiles]);

  return (
    <div className="min-h-screen flex flex-col pb-20 md:pb-0">
      {/* Top Bar Contract: Desktop 3 zones separated by gap-8; compact sticky header on mobile */}
      <header className="sticky top-0 z-30 h-14 bg-white/90 dark:bg-[#0D1117]/90 backdrop-blur-md border-b border-slate-200 dark:border-slate-800">
        <div className="max-w-6xl mx-auto h-full px-4 sm:px-6 flex items-center justify-between gap-8">
          <button
            type="button"
            onClick={() => {
              setOpenDeck(null);
              setActiveTab('home');
            }}
            className="text-lg font-display font-extrabold tracking-tight text-slate-900 dark:text-white whitespace-nowrap shrink-0"
          >
            SwipeClean
          </button>

          <nav aria-label="Primary navigation" className="hidden md:flex items-center gap-6 text-sm font-medium">
            {(
              [
                ['home', 'Home'],
                ['review', `Review (${persisted.pendingIds.length + persisted.cloudQueueIds.length})`],
                ['duplicates', `Duplicates (${duplicateGroups.length})`],
                ['bin', `Bin (${persisted.recycleBin.length})`],
                ['settings', 'Settings'],
              ] as [TabKey, string][]
            ).map(([key, label]) => (
              <button
                key={key}
                type="button"
                onClick={() => {
                  setOpenDeck(null);
                  setActiveTab(key);
                }}
                className={`whitespace-nowrap shrink-0 py-1 border-b-2 transition-colors ${
                  activeTab === key && !openDeck
                    ? 'border-emerald-500 text-slate-900 dark:text-white font-semibold'
                    : 'border-transparent text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
                }`}
              >
                {label}
              </button>
            ))}
          </nav>

          <div className="shrink-0">
            <button
              type="button"
              onClick={() => setApkGuideOpen(true)}
              className="min-h-[40px] px-4 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-xs font-semibold whitespace-nowrap shrink-0 transition-colors"
            >
              Android APK Guide
            </button>
          </div>
        </div>
      </header>

      {/* Main Content */}
      <main className="flex-1 max-w-6xl w-full mx-auto px-4 sm:px-6 py-6">
        {openDeck ? (
          <SwipeDeckView
            title={openDeck.title}
            sourceFiles={deckSourceFiles}
            keptIds={keptSet}
            pendingIds={pendingSet}
            cloudIds={cloudSet}
            activeCloudLabel={activeCloudLabel}
            defaultSort={persisted.defaultSort}
            onSwipe={handleSwipe}
            onUndo={handleUndo}
            onBack={() => setOpenDeck(null)}
            onOpenReview={() => {
              setOpenDeck(null);
              setActiveTab('review');
            }}
            onOpenSettings={() => {
              setOpenDeck(null);
              setActiveTab('settings');
            }}
          />
        ) : activeTab === 'home' ? (
          <div className="flex flex-col gap-6">
            {/* Storage + Counters Summary */}
            <div className="grid grid-cols-1 lg:grid-cols-3 gap-4">
              <div className="lg:col-span-2 rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#131922] p-5">
                <div className="flex flex-wrap items-center justify-between gap-4 mb-4">
                  <div>
                    <p className="text-xs font-medium text-slate-500 dark:text-slate-400">
                      Space freed so far
                    </p>
                    <p
                      data-testid="space-freed-counter"
                      className="text-2xl sm:text-3xl font-display font-extrabold text-emerald-500 tabular-nums mt-0.5"
                    >
                      {formatBytes(persisted.freedBytes)}
                    </p>
                  </div>
                  <div className="text-left sm:text-right">
                    <p className="text-xs font-medium text-slate-500 dark:text-slate-400">
                      Queued to delete
                    </p>
                    <p
                      data-testid="queued-counter"
                      className="text-xl sm:text-2xl font-display font-bold text-slate-900 dark:text-white tabular-nums mt-0.5"
                    >
                      {persisted.pendingIds.length} {persisted.pendingIds.length === 1 ? 'file' : 'files'} · {formatBytes(pendingBytes)}
                    </p>
                  </div>
                </div>

                <div className="h-2.5 w-full rounded-full bg-slate-200 dark:bg-slate-800 overflow-hidden">
                  <div
                    className="h-full bg-emerald-500 transition-all duration-300"
                    style={{ width: `${usedRatioPct}%` }}
                  />
                </div>
                <p className="mt-2 text-xs text-slate-500 dark:text-slate-400 tabular-nums">
                  {formatBytes(currentUsedBytes)} used of {formatBytes(totalStorageBytes)} ({formatBytes(totalStorageBytes - currentUsedBytes)} free)
                </p>
              </div>

              <div className="rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#131922] p-5 flex flex-col justify-between gap-4">
                <div>
                  <h2 className="text-base font-bold">Ready to confirm?</h2>
                  <p className="text-xs text-slate-500 dark:text-slate-400 mt-1">
                    Nothing is ever deleted on swipe until you confirm on the Review screen.
                  </p>
                </div>
                <button
                  type="button"
                  onClick={() => setActiveTab('review')}
                  className="min-h-[44px] w-full rounded-xl bg-slate-900 dark:bg-slate-800 hover:opacity-90 text-white text-xs font-semibold transition-opacity tabular-nums"
                >
                  Open Review Queue ({persisted.pendingIds.length + persisted.cloudQueueIds.length})
                </button>
              </div>
            </div>

            {/* Section switcher: Media-wise / App-wise / Monthly */}
            <div className="flex flex-wrap items-center justify-between gap-3">
              <div className="inline-flex items-center gap-1 p-1 rounded-xl bg-slate-200/70 dark:bg-[#131922] border border-slate-200 dark:border-slate-800">
                {(
                  [
                    ['media', 'Media-wise', Layers],
                    ['apps', 'App-wise', FolderOpen],
                    ['monthly', 'Monthly', Calendar],
                  ] as [HomeSectionKey, string, typeof Layers][]
                ).map(([key, label, Icon]) => (
                  <button
                    key={key}
                    type="button"
                    onClick={() => setHomeSection(key)}
                    className={`min-h-[40px] px-4 rounded-lg text-xs font-semibold inline-flex items-center gap-2 transition-colors whitespace-nowrap ${
                      homeSection === key
                        ? 'bg-white dark:bg-slate-800 text-slate-900 dark:text-white shadow-sm'
                        : 'text-slate-600 dark:text-slate-400 hover:text-slate-900 dark:hover:text-white'
                    }`}
                  >
                    <Icon className="w-4 h-4" />
                    {label}
                  </button>
                ))}
              </div>
              <p className="text-xs text-slate-500 dark:text-slate-400">
                Tap any group to launch its swipe deck
              </p>
            </div>

            {/* Group Cards */}
            <div className="grid grid-cols-1 sm:grid-cols-2 lg:grid-cols-3 gap-4">
              {currentGroups.map((group) => {
                const pct =
                  group.files.length === 0
                    ? 0
                    : Math.round((group.reviewed / group.files.length) * 100);
                return (
                  <button
                    key={group.id}
                    type="button"
                    onClick={() =>
                      setOpenDeck({
                        title: group.title,
                        fileIds: group.files.map((f) => f.id),
                      })
                    }
                    className="text-left rounded-2xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#131922] p-5 hover:border-emerald-500/60 transition-colors group"
                  >
                    <div className="flex items-center justify-between gap-2 mb-3">
                      <h3 className="font-bold text-base truncate">{group.title}</h3>
                      <div className="flex items-center gap-1 shrink-0">
                        <span className="font-mono-num text-sm font-bold text-emerald-500 tabular-nums">
                          {formatBytes(group.totalSizeBytes)}
                        </span>
                        <ChevronRight className="w-4 h-4 text-slate-400 group-hover:translate-x-0.5 transition-transform" />
                      </div>
                    </div>

                    <div className="flex items-center justify-between text-xs text-slate-500 dark:text-slate-400 mb-2 tabular-nums">
                      <span>
                        {group.reviewed} of {group.files.length} reviewed
                      </span>
                      <span>{pct}%</span>
                    </div>

                    <div className="h-1.5 w-full rounded-full bg-slate-200 dark:bg-slate-800 overflow-hidden">
                      <div
                        className="h-full bg-emerald-500 transition-all duration-200"
                        style={{ width: `${pct}%` }}
                      />
                    </div>
                  </button>
                );
              })}
            </div>
          </div>
        ) : activeTab === 'review' ? (
          <ReviewQueueView
            queue={pendingFiles}
            cloudQueue={cloudFiles}
            activeCloudAccount={activeCloudAccount}
            cloudFolderName={activeCloudFolderLabel}
            cloudFolders={persisted.cloudFolders}
            deleteLocalAfterCloud={persisted.deleteLocalAfterCloud}
            onUnqueue={handleUnqueue}
            onConfirmDelete={handleConfirmDelete}
            onUnqueueCloud={handleUnqueueCloud}
            onConfirmUploadCloud={handleConfirmUploadCloud}
            onCreateCloudFolder={handleCreateCloudFolder}
            onSelectCloudFolder={handleSelectCloudFolder}
            onOpenSettings={() => setActiveTab('settings')}
          />
        ) : activeTab === 'duplicates' ? (
          <DuplicatesView
            groups={duplicateGroups}
            onKeepOneAndQueueRest={handleKeepDuplicateBest}
          />
        ) : activeTab === 'bin' ? (
          <RecycleBinView
            entries={persisted.recycleBin}
            retentionDays={persisted.retentionDays}
            onRestore={handleRestoreBinEntry}
            onDeleteForever={handleDeleteBinForever}
            onEmptyBin={() => setPersisted((prev) => ({ ...prev, recycleBin: [] }))}
          />
        ) : (
          <SettingsView
            themeChoice={persisted.themeChoice}
            defaultSort={persisted.defaultSort}
            retentionDays={persisted.retentionDays}
            hapticsEnabled={persisted.hapticsEnabled}
            keptCount={persisted.keptIds.length}
            binCount={persisted.recycleBin.length}
            freedBytes={persisted.freedBytes}
            deletedCount={persisted.deletedCount}
            cloudAccounts={persisted.cloudAccounts}
            activeCloudProvider={persisted.activeCloudProvider}
            cloudFolderName={persisted.cloudFolderName}
            googleFolderName={persisted.googleFolderName}
            oneDriveFolderName={persisted.oneDriveFolderName}
            cloudFolders={persisted.cloudFolders}
            deleteLocalAfterCloud={persisted.deleteLocalAfterCloud}
            onConnectCloud={handleConnectCloud}
            onDisconnectCloud={handleDisconnectCloud}
            onChangeActiveCloud={(activeCloudProvider) =>
              setPersisted((prev) => ({ ...prev, activeCloudProvider }))
            }
            onChangeCloudFolder={(cloudFolderName) =>
              setPersisted((prev) => ({ ...prev, cloudFolderName }))
            }
            onCreateCloudFolder={handleCreateCloudFolder}
            onSelectCloudFolder={handleSelectCloudFolder}
            onToggleDeleteAfterCloud={() =>
              setPersisted((prev) => ({
                ...prev,
                deleteLocalAfterCloud: !prev.deleteLocalAfterCloud,
              }))
            }
            onChangeTheme={(themeChoice) => setPersisted((prev) => ({ ...prev, themeChoice }))}
            onChangeDefaultSort={(defaultSort) => setPersisted((prev) => ({ ...prev, defaultSort }))}
            onChangeRetentionDays={(retentionDays) =>
              setPersisted((prev) => ({ ...prev, retentionDays }))
            }
            onToggleHaptics={() =>
              setPersisted((prev) => ({ ...prev, hapticsEnabled: !prev.hapticsEnabled }))
            }
            onResetKeptFiles={() => setPersisted((prev) => ({ ...prev, keptIds: [] }))}
            onClearBin={() => setPersisted((prev) => ({ ...prev, recycleBin: [] }))}
            onShowOnboarding={() =>
              setPersisted((prev) => ({ ...prev, onboardingCompleted: false }))
            }
          />
        )}
      </main>

      {/* Mobile Bottom Navigation Bar (compact 64px height, <=15% sticky budget with header) */}
      <nav
        aria-label="Mobile bottom navigation"
        className="md:hidden fixed bottom-0 left-0 right-0 z-30 h-16 bg-white/95 dark:bg-[#0D1117]/95 backdrop-blur-md border-t border-slate-200 dark:border-slate-800 grid grid-cols-5"
      >
        {(
          [
            ['home', 'Home', Home, 0],
            ['review', 'Review', ListChecks, persisted.pendingIds.length + persisted.cloudQueueIds.length],
            ['duplicates', 'Dupes', Copy, duplicateGroups.length],
            ['bin', 'Bin', Trash2, persisted.recycleBin.length],
            ['settings', 'Settings', Settings, 0],
          ] as [TabKey, string, typeof Home, number][]
        ).map(([key, label, Icon, badge]) => {
          const active = activeTab === key && !openDeck;
          return (
            <button
              key={key}
              type="button"
              onClick={() => {
                setOpenDeck(null);
                setActiveTab(key);
              }}
              className={`flex flex-col items-center justify-center relative ${
                active ? 'text-emerald-500 font-semibold' : 'text-slate-500 dark:text-slate-400'
              }`}
            >
              <div className="relative">
                <Icon className="w-5 h-5" />
                {badge > 0 && (
                  <span className="absolute -top-1.5 -right-2.5 min-w-[16px] h-4 px-1 rounded-full bg-red-500 text-white text-[10px] font-bold flex items-center justify-center tabular-nums">
                    {badge}
                  </span>
                )}
              </div>
              <span className="text-[10px] mt-1">{label}</span>
            </button>
          );
        })}
      </nav>

      {!persisted.onboardingCompleted && (
        <OnboardingModal
          onComplete={() => setPersisted((prev) => ({ ...prev, onboardingCompleted: true }))}
        />
      )}

      {apkGuideOpen && <ApkGuideModal onClose={() => setApkGuideOpen(false)} />}
    </div>
  );
}
