import React, { useEffect, useRef, useState } from 'react';
import {
  ArrowLeft,
  ArrowUp,
  Check,
  CloudUpload,
  FileText,
  Maximize2,
  Pause,
  Play,
  RotateCcw,
  Trash2,
  Volume2,
  VolumeX,
  X,
} from 'lucide-react';
import {
  filterAndSortDeck,
  formatBytes,
  formatDuration,
  type ScannedFile,
  type SizeFilterKey,
  type SortOption,
  type SwipeAction,
  type SwipeHistoryItem,
} from '../domain/swipecleanLogic';

interface SwipeDeckViewProps {
  title: string;
  sourceFiles: ScannedFile[];
  keptIds: Set<string>;
  pendingIds: Set<string>;
  cloudIds: Set<string>;
  activeCloudLabel: string | null;
  defaultSort: SortOption;
  onSwipe: (file: ScannedFile, action: SwipeAction) => void;
  onUndo: (item: SwipeHistoryItem) => void;
  onBack: () => void;
  onOpenReview: () => void;
  onOpenSettings: () => void;
}

const SIZE_FILTER_OPTIONS: { key: SizeFilterKey; label: string; minBytes: number }[] = [
  { key: 'all', label: 'All sizes', minBytes: 0 },
  { key: '10mb', label: '> 10 MB', minBytes: 10 * 1024 * 1024 },
  { key: '50mb', label: '> 50 MB', minBytes: 50 * 1024 * 1024 },
  { key: '100mb', label: '> 100 MB', minBytes: 100 * 1024 * 1024 },
  { key: '500mb', label: '> 500 MB', minBytes: 500 * 1024 * 1024 },
];

export function SwipeDeckView({
  title,
  sourceFiles,
  keptIds,
  pendingIds,
  cloudIds,
  activeCloudLabel,
  defaultSort,
  onSwipe,
  onUndo,
  onBack,
  onOpenReview,
  onOpenSettings,
}: SwipeDeckViewProps) {
  const [sort, setSort] = useState<SortOption>(defaultSort);
  const [sizeFilter, setSizeFilter] = useState<SizeFilterKey>('all');
  const [customMb, setCustomMb] = useState(25);
  const [sessionSkippedIds, setSessionSkippedIds] = useState<Set<string>>(() => new Set());
  const [undoStack, setUndoStack] = useState<SwipeHistoryItem[]>([]);
  const [dragOffset, setDragOffset] = useState({ x: 0, y: 0 });
  const [isDragging, setIsDragging] = useState(false);
  const [previewOpen, setPreviewOpen] = useState(false);
  const [cloudPromptOpen, setCloudPromptOpen] = useState(false);
  const [zoomScale, setZoomScale] = useState(1);
  const [videoPlaying, setVideoPlaying] = useState(false);
  const [videoMuted, setVideoMuted] = useState(false);
  const [audioPlaying, setAudioPlaying] = useState(false);
  const [audioProgress, setAudioProgress] = useState(0);
  const pointerStartRef = useRef<{ x: number; y: number } | null>(null);

  const minBytes =
    sizeFilter === 'custom'
      ? customMb * 1024 * 1024
      : SIZE_FILTER_OPTIONS.find((o) => o.key === sizeFilter)?.minBytes ?? 0;

  const deck = filterAndSortDeck(sourceFiles, {
    keptIds,
    pendingIds,
    cloudIds,
    sessionSkippedIds,
    sort,
    minSizeBytes: minBytes,
  });

  const currentFile = deck[0] ?? null;
  const nextFile = deck[1] ?? null;

  const reviewedCount = sourceFiles.filter(
    (f) => keptIds.has(f.id) || pendingIds.has(f.id) || cloudIds.has(f.id) || sessionSkippedIds.has(f.id),
  ).length;
  const progressPct = sourceFiles.length === 0 ? 0 : Math.round((reviewedCount / sourceFiles.length) * 100);
  const totalReviewCount = pendingIds.size + cloudIds.size;

  useEffect(() => {
    setVideoPlaying(false);
    setAudioPlaying(false);
    setAudioProgress(0);
    setZoomScale(1);
  }, [currentFile?.id]);

  useEffect(() => {
    if (!audioPlaying) return;
    const timer = window.setInterval(() => {
      setAudioProgress((prev) => (prev >= 100 ? 0 : prev + 2));
    }, 250);
    return () => window.clearInterval(timer);
  }, [audioPlaying]);

  const commitSwipe = (action: SwipeAction) => {
    if (!currentFile) return;
    if (action === 'skip') {
      setSessionSkippedIds((prev) => new Set(prev).add(currentFile.id));
    }
    setUndoStack((prev) => [...prev, { file: currentFile, action }]);
    setDragOffset({ x: 0, y: 0 });
    setIsDragging(false);
    onSwipe(currentFile, action);
  };

  const handleMoveToCloudClick = () => {
    if (!currentFile) return;
    if (!activeCloudLabel) {
      setCloudPromptOpen(true);
      return;
    }
    commitSwipe('cloud');
  };

  const handleUndoClick = () => {
    if (undoStack.length === 0) return;
    const last = undoStack[undoStack.length - 1];
    setUndoStack((prev) => prev.slice(0, -1));
    if (last.action === 'skip') {
      setSessionSkippedIds((prev) => {
        const next = new Set(prev);
        next.delete(last.file.id);
        return next;
      });
    }
    onUndo(last);
  };

  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      if (previewOpen || cloudPromptOpen || !currentFile) return;
      if (e.key === 'ArrowRight') {
        e.preventDefault();
        commitSwipe('keep');
      } else if (e.key === 'ArrowLeft') {
        e.preventDefault();
        commitSwipe('delete');
      } else if (e.key === 'ArrowUp') {
        e.preventDefault();
        commitSwipe('skip');
      }
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  });

  const handlePointerDown = (e: React.PointerEvent) => {
    if ((e.target as HTMLElement).closest('button, input')) return;
    pointerStartRef.current = { x: e.clientX, y: e.clientY };
    setIsDragging(true);
    (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
  };

  const handlePointerMove = (e: React.PointerEvent) => {
    if (!isDragging || !pointerStartRef.current) return;
    setDragOffset({
      x: e.clientX - pointerStartRef.current.x,
      y: e.clientY - pointerStartRef.current.y,
    });
  };

  const handlePointerUp = () => {
    if (!isDragging) return;
    setIsDragging(false);
    pointerStartRef.current = null;
    if (-dragOffset.y > 85 && -dragOffset.y > Math.abs(dragOffset.x)) {
      commitSwipe('skip');
    } else if (dragOffset.x > 100) {
      commitSwipe('keep');
    } else if (dragOffset.x < -100) {
      commitSwipe('delete');
    } else {
      setDragOffset({ x: 0, y: 0 });
    }
  };

  const keepOpacity = Math.max(0, Math.min(1, dragOffset.x / 100));
  const deleteOpacity = Math.max(0, Math.min(1, -dragOffset.x / 100));
  const skipOpacity =
    -dragOffset.y > Math.abs(dragOffset.x) ? Math.max(0, Math.min(1, -dragOffset.y / 85)) : 0;

  const sessionQueuedBytes = undoStack
    .filter((i) => i.action === 'delete' || i.action === 'cloud')
    .reduce((sum, i) => sum + i.file.sizeBytes, 0);

  return (
    <div className="flex flex-col gap-4">
      {/* Deck header */}
      <div className="flex items-center justify-between gap-2">
        <div className="flex items-center gap-2.5 min-w-0">
          <button
            type="button"
            onClick={onBack}
            aria-label="Back to Home"
            className="min-h-[44px] min-w-[44px] rounded-xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#131922] flex items-center justify-center hover:bg-slate-50 dark:hover:bg-slate-800/70 transition-colors shrink-0"
          >
            <ArrowLeft className="w-5 h-5" />
          </button>
          <div className="min-w-0">
            <h2 className="text-base sm:text-xl font-bold tracking-tight truncate">{title}</h2>
            <p className="text-xs text-slate-500 dark:text-slate-400 tabular-nums truncate">
              {reviewedCount} of {sourceFiles.length} reviewed · {progressPct}%
            </p>
          </div>
        </div>

        <div className="flex items-center gap-1.5 sm:gap-2 shrink-0">
          <label className="sr-only" htmlFor="deck-sort-select">
            Sort files
          </label>
          <select
            id="deck-sort-select"
            value={sort}
            onChange={(e) => setSort(e.target.value as SortOption)}
            className="min-h-[44px] max-w-[120px] sm:max-w-none rounded-xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#131922] px-2.5 sm:px-3 text-xs font-medium"
          >
            <option value="largestFirst">Largest first</option>
            <option value="smallestFirst">Smallest first</option>
            <option value="newestFirst">Newest first</option>
            <option value="oldestFirst">Oldest first</option>
            <option value="nameAsc">Name A–Z</option>
          </select>

          <button
            type="button"
            onClick={onOpenReview}
            className="min-h-[44px] px-3 sm:px-4 rounded-xl bg-slate-900 dark:bg-slate-800 text-white text-xs font-semibold hover:opacity-90 transition-opacity whitespace-nowrap tabular-nums"
          >
            Review ({totalReviewCount})
          </button>
        </div>
      </div>

      {/* Progress bar */}
      <div className="h-1.5 w-full rounded-full bg-slate-200 dark:bg-slate-800 overflow-hidden">
        <div
          className="h-full bg-emerald-500 transition-all duration-200"
          style={{ width: `${progressPct}%` }}
        />
      </div>

      {/* Large-files filter bar */}
      <div className="flex items-center gap-2 overflow-x-auto pb-1">
        {SIZE_FILTER_OPTIONS.map((opt) => (
          <button
            key={opt.key}
            type="button"
            onClick={() => setSizeFilter(opt.key)}
            className={`min-h-[40px] px-3.5 rounded-xl text-xs font-semibold whitespace-nowrap shrink-0 border transition-colors ${
              sizeFilter === opt.key
                ? 'bg-emerald-600 border-emerald-600 text-white'
                : 'bg-white dark:bg-[#131922] border-slate-200 dark:border-slate-800 text-slate-700 dark:text-slate-300'
            }`}
          >
            {opt.label}
          </button>
        ))}
        <button
          type="button"
          onClick={() => setSizeFilter('custom')}
          className={`min-h-[40px] px-3.5 rounded-xl text-xs font-semibold whitespace-nowrap shrink-0 border transition-colors ${
            sizeFilter === 'custom'
              ? 'bg-emerald-600 border-emerald-600 text-white'
              : 'bg-white dark:bg-[#131922] border-slate-200 dark:border-slate-800 text-slate-700 dark:text-slate-300'
          }`}
        >
          Custom ({customMb} MB+)
        </button>
        {sizeFilter === 'custom' && (
          <input
            type="range"
            aria-label="Custom minimum size in megabytes"
            min={1}
            max={500}
            value={customMb}
            onChange={(e) => setCustomMb(Number(e.target.value))}
            className="w-28 accent-emerald-500"
          />
        )}
      </div>

      {/* Card Stack or All Done Celebration */}
      {!currentFile ? (
        <div className="rounded-3xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#131922] p-8 sm:p-12 text-center">
          <div className="w-16 h-16 rounded-full bg-emerald-500/15 text-emerald-500 flex items-center justify-center mx-auto mb-4">
            <Check className="w-8 h-8" />
          </div>
          <h3 className="text-2xl font-bold mb-2">All done!</h3>
          <p className="text-sm text-slate-600 dark:text-slate-400 max-w-md mx-auto mb-6">
            {sessionQueuedBytes > 0
              ? `You queued ${formatBytes(sessionQueuedBytes)} for review in this session.`
              : 'No remaining files match the current filter in this group.'}
          </p>
          <div className="flex flex-wrap items-center justify-center gap-3">
            {undoStack.length > 0 && (
              <button
                type="button"
                onClick={handleUndoClick}
                className="min-h-[44px] px-5 rounded-xl border border-slate-300 dark:border-slate-700 text-sm font-semibold hover:bg-slate-50 dark:hover:bg-slate-800"
              >
                Undo last swipe
              </button>
            )}
            {pendingIds.size > 0 && (
              <button
                type="button"
                onClick={onOpenReview}
                className="min-h-[44px] px-5 rounded-xl bg-emerald-600 hover:bg-emerald-500 text-white text-sm font-semibold"
              >
                Open Review Queue ({pendingIds.size})
              </button>
            )}
          </div>
        </div>
      ) : (
        <div className="flex flex-col items-center">
          <div className="relative w-full max-w-md h-[356px] sm:h-[480px] select-none">
            {/* Next card underneath */}
            {nextFile && (
              <div
                aria-hidden="true"
                className="absolute inset-0 rounded-3xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#131922] overflow-hidden scale-[0.94] translate-y-3 opacity-60 pointer-events-none"
              >
                <CardVisualBody
                  file={nextFile}
                  videoPlaying={false}
                  videoMuted={false}
                  audioPlaying={false}
                  audioProgress={0}
                  onToggleVideo={() => {}}
                  onToggleMute={() => {}}
                  onToggleAudio={() => {}}
                  onOpenPreview={() => {}}
                />
              </div>
            )}

            {/* Active top swipeable card */}
            <div
              data-testid="active-swipe-card"
              onPointerDown={handlePointerDown}
              onPointerMove={handlePointerMove}
              onPointerUp={handlePointerUp}
              onPointerCancel={handlePointerUp}
              style={{
                transform: `translate3d(${dragOffset.x}px, ${dragOffset.y}px, 0) rotate(${(dragOffset.x / 450) * 14}deg)`,
                transition: isDragging ? 'none' : 'transform 220ms cubic-bezier(0.16, 1, 0.3, 1)',
              }}
              className="absolute inset-0 rounded-3xl border border-slate-200 dark:border-slate-800 bg-white dark:bg-[#131922] shadow-xl overflow-hidden flex flex-col touch-none cursor-grab active:cursor-grabbing"
            >
              {/* Stamps */}
              {keepOpacity > 0.05 && (
                <div
                  style={{ opacity: keepOpacity }}
                  className="absolute top-6 left-5 z-20 px-4 py-1.5 rounded-xl border-4 border-emerald-500 bg-emerald-500/15 text-emerald-500 font-extrabold text-xl tracking-widest -rotate-12 pointer-events-none"
                >
                  KEEP
                </div>
              )}
              {deleteOpacity > 0.05 && (
                <div
                  style={{ opacity: deleteOpacity }}
                  className="absolute top-6 right-5 z-20 px-4 py-1.5 rounded-xl border-4 border-red-500 bg-red-500/15 text-red-500 font-extrabold text-xl tracking-widest rotate-12 pointer-events-none"
                >
                  DELETE
                </div>
              )}
              {skipOpacity > 0.05 && (
                <div
                  style={{ opacity: skipOpacity }}
                  className="absolute bottom-28 left-1/2 -translate-x-1/2 z-20 px-4 py-1.5 rounded-xl border-4 border-blue-500 bg-blue-500/15 text-blue-500 font-extrabold text-xl tracking-widest pointer-events-none"
                >
                  SKIP
                </div>
              )}

              <CardVisualBody
                file={currentFile}
                videoPlaying={videoPlaying}
                videoMuted={videoMuted}
                audioPlaying={audioPlaying}
                audioProgress={audioProgress}
                onToggleVideo={() => setVideoPlaying((v) => !v)}
                onToggleMute={() => setVideoMuted((m) => !m)}
                onToggleAudio={() => setAudioPlaying((a) => !a)}
                onOpenPreview={() => setPreviewOpen(true)}
              />
            </div>
          </div>

          {/* 4 Thumb-friendly action buttons */}
          <div className="w-full max-w-md flex items-center justify-around mt-3 sm:mt-5">
            <button
              type="button"
              onClick={handleUndoClick}
              disabled={undoStack.length === 0}
              aria-label="Undo last swipe"
              className="flex flex-col items-center gap-1 disabled:opacity-35"
            >
              <span className="w-11 h-11 sm:w-12 sm:h-12 rounded-full border border-slate-300 dark:border-slate-700 bg-white dark:bg-[#131922] flex items-center justify-center">
                <RotateCcw className="w-5 h-5" />
              </span>
              <span className="text-[11px] font-medium text-slate-500 dark:text-slate-400">Undo</span>
            </button>

            <button
              type="button"
              onClick={() => commitSwipe('delete')}
              aria-label="Delete (queue file)"
              className="flex flex-col items-center gap-1 group"
            >
              <span className="w-14 h-14 sm:w-16 sm:h-16 rounded-full border border-red-500/40 bg-red-500/10 text-red-500 group-hover:bg-red-500/20 flex items-center justify-center transition-colors">
                <Trash2 className="w-6 h-6 sm:w-7 sm:h-7" />
              </span>
              <span className="text-[11px] font-semibold text-red-500">Delete</span>
            </button>

            <button
              type="button"
              onClick={() => commitSwipe('skip')}
              aria-label="Skip for later"
              className="flex flex-col items-center gap-1 group"
            >
              <span className="w-12 h-12 sm:w-13 sm:h-13 rounded-full border border-blue-500/40 bg-blue-500/10 text-blue-500 group-hover:bg-blue-500/20 flex items-center justify-center transition-colors">
                <ArrowUp className="w-5 h-5" />
              </span>
              <span className="text-[11px] font-semibold text-blue-500">Skip</span>
            </button>

            <button
              type="button"
              onClick={() => commitSwipe('keep')}
              aria-label="Keep file"
              className="flex flex-col items-center gap-1 group"
            >
              <span className="w-14 h-14 sm:w-16 sm:h-16 rounded-full border border-emerald-500/40 bg-emerald-500/10 text-emerald-500 group-hover:bg-emerald-500/20 flex items-center justify-center transition-colors">
                <Check className="w-6 h-6 sm:w-7 sm:h-7" />
              </span>
              <span className="text-[11px] font-semibold text-emerald-500">Keep</span>
            </button>
          </div>

          <button
            type="button"
            onClick={handleMoveToCloudClick}
            className="mt-3 w-full max-w-md min-h-[46px] px-4 rounded-xl border border-sky-500/45 bg-sky-500/10 hover:bg-sky-500/15 text-sky-600 dark:text-sky-400 text-xs font-bold inline-flex items-center justify-center gap-2 transition-colors"
          >
            <CloudUpload className="w-4 h-4" />
            {activeCloudLabel ? `Move to ${activeCloudLabel}` : 'Move to Cloud'}
          </button>

          <p className="hidden sm:block mt-2.5 text-xs text-slate-500 dark:text-slate-400">
            Drag card or use arrow keys (Left = Delete · Up = Skip · Right = Keep)
          </p>
        </div>
      )}

      {/* Prompt when Move to Cloud clicked without connected account */}
      {cloudPromptOpen && (
        <div
          role="dialog"
          aria-modal="true"
          aria-label="No cloud drive connected"
          className="fixed inset-0 z-50 flex items-center justify-center bg-slate-950/80 backdrop-blur-sm p-4"
        >
          <div className="w-full max-w-md rounded-2xl bg-white dark:bg-[#131922] border border-slate-200 dark:border-slate-800 p-6 shadow-2xl">
            <h3 className="text-lg font-bold mb-2">No cloud drive connected</h3>
            <p className="text-sm text-slate-600 dark:text-slate-400 mb-6">
              Connect Google Drive or Microsoft OneDrive in Settings (optional) before moving files to the cloud.
            </p>
            <div className="flex items-center justify-end gap-3">
              <button
                type="button"
                onClick={() => setCloudPromptOpen(false)}
                className="min-h-[44px] px-4 rounded-xl border border-slate-300 dark:border-slate-700 text-sm font-semibold"
              >
                Cancel
              </button>
              <button
                type="button"
                onClick={() => {
                  setCloudPromptOpen(false);
                  onOpenSettings();
                }}
                className="min-h-[44px] px-5 rounded-xl bg-sky-600 hover:bg-sky-500 text-white text-sm font-semibold"
              >
                Open Settings
              </button>
            </div>
          </div>
        </div>
      )}

      {/* Full-screen Pinch/Zoom Preview Modal */}
      {previewOpen && currentFile && (
        <div
          role="dialog"
          aria-modal="true"
          aria-label={`Full preview of ${currentFile.name}`}
          className="fixed inset-0 z-50 bg-black/95 text-white flex flex-col"
        >
          <div className="flex items-center justify-between px-4 py-3 border-b border-white/10">
            <div className="min-w-0">
              <p className="font-semibold truncate">{currentFile.name}</p>
              <p className="text-xs text-slate-400 tabular-nums">
                {formatBytes(currentFile.sizeBytes)} · {currentFile.path}
              </p>
            </div>
            <div className="flex items-center gap-2 shrink-0">
              {currentFile.category === 'Photos' && (
                <>
                  <button
                    type="button"
                    onClick={() => setZoomScale((z) => Math.max(1, z - 0.5))}
                    className="min-h-[44px] px-3 rounded-lg bg-white/10 text-xs font-semibold"
                  >
                    -
                  </button>
                  <span className="text-xs tabular-nums w-12 text-center">{Math.round(zoomScale * 100)}%</span>
                  <button
                    type="button"
                    onClick={() => setZoomScale((z) => Math.min(4, z + 0.5))}
                    className="min-h-[44px] px-3 rounded-lg bg-white/10 text-xs font-semibold"
                  >
                    +
                  </button>
                </>
              )}
              <button
                type="button"
                aria-label="Close preview"
                onClick={() => setPreviewOpen(false)}
                className="min-h-[44px] min-w-[44px] rounded-lg bg-white/10 flex items-center justify-center"
              >
                <X className="w-5 h-5" />
              </button>
            </div>
          </div>
          <div className="flex-1 flex items-center justify-center overflow-auto p-6">
            {currentFile.previewUrl ? (
              <img
                src={currentFile.previewUrl}
                alt={currentFile.name}
                referrerPolicy="no-referrer"
                style={{ transform: `scale(${zoomScale})` }}
                className="max-h-full max-w-full object-contain transition-transform duration-150 rounded-lg"
              />
            ) : (
              <div className="text-center">
                <FileText className="w-16 h-16 mx-auto text-slate-400 mb-3" />
                <p className="text-sm text-slate-300">{currentFile.mimeType}</p>
              </div>
            )}
          </div>
        </div>
      )}
    </div>
  );
}

interface CardVisualBodyProps {
  file: ScannedFile;
  videoPlaying: boolean;
  videoMuted: boolean;
  audioPlaying: boolean;
  audioProgress: number;
  onToggleVideo: () => void;
  onToggleMute: () => void;
  onToggleAudio: () => void;
  onOpenPreview: () => void;
}

function CardVisualBody({
  file,
  videoPlaying,
  videoMuted,
  audioPlaying,
  audioProgress,
  onToggleVideo,
  onToggleMute,
  onToggleAudio,
  onOpenPreview,
}: CardVisualBodyProps) {
  const dateStr = new Date(file.dateModifiedMs).toLocaleDateString('en-US', {
    day: 'numeric',
    month: 'short',
    year: 'numeric',
  });

  return (
    <>
      <div className="relative flex-1 bg-slate-900 overflow-hidden">
        {file.category === 'Photos' && file.previewUrl && (
          <img
            src={file.previewUrl}
            alt={file.name}
            referrerPolicy="no-referrer"
            className="w-full h-full object-cover"
          />
        )}

        {file.category === 'Videos' && (
          <div className="relative w-full h-full">
            {file.previewUrl && (
              <img
                src={file.previewUrl}
                alt={file.name}
                referrerPolicy="no-referrer"
                className={`w-full h-full object-cover transition-transform duration-700 ${
                  videoPlaying ? 'scale-105 brightness-105' : 'brightness-90'
                }`}
              />
            )}
            <button
              type="button"
              onClick={onToggleVideo}
              aria-label={videoPlaying ? 'Pause video preview' : 'Play video preview'}
              className="absolute inset-0 m-auto w-16 h-16 rounded-full bg-black/60 text-white flex items-center justify-center hover:bg-black/75 transition-colors"
            >
              {videoPlaying ? <Pause className="w-7 h-7" /> : <Play className="w-7 h-7 ml-0.5" />}
            </button>
            <div className="absolute top-3 right-3 flex items-center gap-2">
              {file.durationMs && (
                <span className="px-2.5 py-1 rounded-lg bg-black/65 text-white text-xs font-medium tabular-nums">
                  {formatDuration(file.durationMs)}
                </span>
              )}
              <button
                type="button"
                onClick={onToggleMute}
                aria-label={videoMuted ? 'Unmute video' : 'Mute video'}
                className="w-11 h-11 rounded-full bg-black/65 text-white flex items-center justify-center"
              >
                {videoMuted ? <VolumeX className="w-5 h-5" /> : <Volume2 className="w-5 h-5" />}
              </button>
            </div>
          </div>
        )}

        {file.category === 'Audio' && (
          <div className="w-full h-full bg-amber-500/10 flex flex-col items-center justify-center p-6">
            <div className="flex items-end gap-1.5 h-16 mb-6">
              {[22, 42, 30, 56, 38, 60, 44, 52, 28, 48, 32, 40].map((h, i) => (
                <span
                  key={i}
                  style={{ height: `${audioPlaying ? Math.max(16, (h + audioProgress) % 62) : h}px` }}
                  className="w-1.5 rounded-full bg-amber-500/80 transition-all duration-200"
                />
              ))}
            </div>
            <div className="w-full max-w-xs flex items-center gap-3">
              <button
                type="button"
                onClick={onToggleAudio}
                aria-label={audioPlaying ? 'Pause audio' : 'Play audio'}
                className="w-12 h-12 rounded-full bg-amber-500 text-slate-950 flex items-center justify-center shrink-0"
              >
                {audioPlaying ? <Pause className="w-5 h-5" /> : <Play className="w-5 h-5 ml-0.5" />}
              </button>
              <div className="flex-1">
                <div className="h-2 rounded-full bg-slate-700/60 overflow-hidden">
                  <div className="h-full bg-amber-500" style={{ width: `${audioProgress}%` }} />
                </div>
                <p className="mt-1.5 text-xs text-slate-300 tabular-nums">
                  {formatDuration(Math.round(((file.durationMs ?? 0) * audioProgress) / 100))} /{' '}
                  {formatDuration(file.durationMs ?? 0)}
                </p>
              </div>
            </div>
          </div>
        )}

        {(file.category === 'Documents' || file.category === 'Downloads' || file.category === 'Others') && (
          <div className="w-full h-full bg-slate-800/40 flex flex-col items-center justify-center p-6">
            <FileText className="w-16 h-16 text-violet-400 mb-3" />
            <span className="text-sm font-bold tracking-wider uppercase text-violet-300">
              .{file.name.split('.').pop() ?? 'FILE'}
            </span>
          </div>
        )}

        <button
          type="button"
          onClick={onOpenPreview}
          aria-label={`Inspect ${file.name} full screen`}
          className="absolute bottom-3 right-3 w-11 h-11 rounded-full bg-black/55 text-white flex items-center justify-center hover:bg-black/75 transition-colors"
        >
          <Maximize2 className="w-4 h-4" />
        </button>
      </div>

      {/* Metadata footer — unboxed typography with · separators */}
      <div className="p-4 border-t border-slate-200 dark:border-slate-800">
        <div className="flex items-baseline justify-between gap-2">
          <h3 className="font-bold text-base truncate text-slate-900 dark:text-slate-100">{file.name}</h3>
          <span className="font-mono-num text-sm font-bold text-emerald-500 shrink-0 tabular-nums">
            {formatBytes(file.sizeBytes)}
          </span>
        </div>
        <p className="mt-1 text-xs text-slate-500 dark:text-slate-400">
          {file.category} · {dateStr}
          {file.width && file.height ? ` · ${file.width}×${file.height}` : ''}
        </p>
        <p className="mt-1 font-mono-num text-[11px] text-slate-500 dark:text-slate-500 truncate">
          {file.path}
        </p>
      </div>
    </>
  );
}
