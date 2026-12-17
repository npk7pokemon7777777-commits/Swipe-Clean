export type MediaCategory = 'Photos' | 'Videos' | 'Audio' | 'Documents' | 'Downloads' | 'Others';

export type AppSource =
  | 'WhatsApp Images'
  | 'WhatsApp Video'
  | 'WhatsApp Audio'
  | 'WhatsApp Documents'
  | 'WhatsApp Voice Notes'
  | 'Telegram'
  | 'Instagram'
  | 'Screenshots'
  | 'Camera'
  | 'Downloads'
  | 'Others';

export type SortOption = 'largestFirst' | 'smallestFirst' | 'newestFirst' | 'oldestFirst' | 'nameAsc';

export type SizeFilterKey = 'all' | '10mb' | '50mb' | '100mb' | '500mb' | 'custom';

export type SwipeAction = 'keep' | 'delete' | 'skip' | 'cloud';

export type CloudProvider = 'google' | 'microsoft';

export interface CloudAccountInfo {
  provider: CloudProvider;
  email: string;
  displayName: string;
  connectedAtMs: number;
}

export interface CloudFolderNode {
  id: string;
  name: string;
  parentId: string;
  provider: CloudProvider;
}

export const DEFAULT_CLOUD_FOLDERS: CloudFolderNode[] = [
  { id: 'g_cam', name: 'Camera Uploads', parentId: '', provider: 'google' },
  { id: 'g_pics', name: 'Pictures', parentId: '', provider: 'google' },
  { id: 'g_pics_2026', name: '2026', parentId: 'g_pics', provider: 'google' },
  { id: 'g_docs', name: 'Documents', parentId: '', provider: 'google' },
  { id: 'g_backup', name: 'SwipeClean Backup', parentId: '', provider: 'google' },
  { id: 'm_pics', name: 'Pictures', parentId: '', provider: 'microsoft' },
  { id: 'm_roll', name: 'Camera Roll', parentId: 'm_pics', provider: 'microsoft' },
  { id: 'm_docs', name: 'Documents', parentId: '', provider: 'microsoft' },
  { id: 'm_backup', name: 'SwipeClean Backup', parentId: '', provider: 'microsoft' },
];

export function listCloudFoldersForParent(
  folders: CloudFolderNode[],
  provider: CloudProvider,
  parentId: string,
): CloudFolderNode[] {
  return folders
    .filter((f) => f.provider === provider && f.parentId === parentId)
    .sort((a, b) => a.name.toLowerCase().localeCompare(b.name.toLowerCase()));
}

export function buildCloudFolderPath(
  folders: CloudFolderNode[],
  provider: CloudProvider,
  folderId: string,
): string {
  const rootLabel = provider === 'google' ? 'My Drive' : 'OneDrive';
  if (!folderId) return rootLabel;
  const parts: string[] = [];
  let currentId: string | undefined = folderId;
  const seen = new Set<string>();
  while (currentId && !seen.has(currentId)) {
    seen.add(currentId);
    const node = folders.find((f) => f.provider === provider && f.id === currentId);
    if (!node) break;
    parts.unshift(node.name);
    currentId = node.parentId || undefined;
  }
  return parts.length > 0 ? `${rootLabel} / ${parts.join(' / ')}` : rootLabel;
}

export interface ScannedFile {
  id: string;
  name: string;
  path: string;
  sizeBytes: number;
  dateModifiedMs: number;
  mimeType: string;
  category: MediaCategory;
  appSource: AppSource;
  width?: number;
  height?: number;
  durationMs?: number;
  previewUrl?: string;
  sha1Mock?: string;
  dHashHex?: string;
}

export interface MonthGroup {
  key: string;
  label: string;
  files: ScannedFile[];
  totalSizeBytes: number;
}

export interface DuplicateGroup {
  id: string;
  isExact: boolean;
  files: ScannedFile[];
  bestFileId: string;
  potentialSavingsBytes: number;
}

export interface RecycleBinEntry {
  id: string;
  file: ScannedFile;
  deletedAtMs: number;
  retentionDays: number;
}

export interface SwipeHistoryItem {
  file: ScannedFile;
  action: SwipeAction;
}

export function formatBytes(bytes: number): string {
  if (bytes <= 0) return '0 B';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  let value = bytes;
  let idx = 0;
  while (value >= 1024 && idx < units.length - 1) {
    value /= 1024;
    idx++;
  }
  if (idx === 0) return `${Math.round(value)} B`;
  const decimals = value >= 100 || idx === 1 ? 0 : idx >= 3 ? 2 : 1;
  return `${value.toFixed(decimals)} ${units[idx]}`;
}

export function formatDuration(ms: number): string {
  if (ms <= 0) return '0:00';
  const totalSec = Math.round(ms / 1000);
  const mins = Math.floor(totalSec / 60);
  const secs = totalSec % 60;
  return `${mins}:${secs.toString().padStart(2, '0')}`;
}

export function detectAppSource(rawPath: string): AppSource {
  const p = rawPath.replace(/\\/g, '/').toLowerCase();
  if (p.includes('whatsapp')) {
    if (p.includes('voice notes')) return 'WhatsApp Voice Notes';
    if (p.includes('whatsapp video') || p.includes('/video/')) return 'WhatsApp Video';
    if (p.includes('whatsapp audio') || p.includes('/audio/')) return 'WhatsApp Audio';
    if (p.includes('whatsapp documents') || p.includes('/documents/')) return 'WhatsApp Documents';
    if (p.includes('whatsapp images') || p.includes('/images/')) return 'WhatsApp Images';
    return 'WhatsApp Documents';
  }
  if (p.includes('/telegram/') || p.includes('org.telegram.messenger')) return 'Telegram';
  if (p.includes('/instagram/') || p.includes('com.instagram.android')) return 'Instagram';
  if (p.includes('/screenshots/')) return 'Screenshots';
  if (p.includes('/dcim/camera')) return 'Camera';
  if (p.includes('/download/') || p.includes('/downloads/')) return 'Downloads';
  return 'Others';
}

export function groupFilesByMonth(files: ScannedFile[]): MonthGroup[] {
  const map = new Map<string, { label: string; files: ScannedFile[]; totalSizeBytes: number }>();
  const months = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December',
  ];

  for (const file of files) {
    const dt = new Date(file.dateModifiedMs);
    const y = dt.getUTCFullYear();
    const m = dt.getUTCMonth();
    const key = `${y}-${String(m + 1).padStart(2, '0')}`;
    const label = `${months[m]} ${y}`;
    const existing = map.get(key);
    if (existing) {
      existing.files.push(file);
      existing.totalSizeBytes += file.sizeBytes;
    } else {
      map.set(key, { label, files: [file], totalSizeBytes: file.sizeBytes });
    }
  }

  return Array.from(map.entries())
    .sort(([a], [b]) => b.localeCompare(a))
    .map(([key, val]) => ({ key, ...val }));
}

export function filterAndSortDeck(
  files: ScannedFile[],
  options: {
    keptIds: Set<string>;
    pendingIds: Set<string>;
    cloudIds?: Set<string>;
    sessionSkippedIds?: Set<string>;
    sort: SortOption;
    minSizeBytes: number;
  },
): ScannedFile[] {
  const { keptIds, pendingIds, cloudIds, sessionSkippedIds, sort, minSizeBytes } = options;
  const filtered = files.filter((f) => {
    if (keptIds.has(f.id)) return false;
    if (pendingIds.has(f.id)) return false;
    if (cloudIds?.has(f.id)) return false;
    if (sessionSkippedIds?.has(f.id)) return false;
    if (minSizeBytes > 0 && f.sizeBytes < minSizeBytes) return false;
    return true;
  });

  return filtered.sort((a, b) => {
    switch (sort) {
      case 'largestFirst':
        return b.sizeBytes - a.sizeBytes;
      case 'smallestFirst':
        return a.sizeBytes - b.sizeBytes;
      case 'newestFirst':
        return b.dateModifiedMs - a.dateModifiedMs;
      case 'oldestFirst':
        return a.dateModifiedMs - b.dateModifiedMs;
      case 'nameAsc':
        return a.name.toLowerCase().localeCompare(b.name.toLowerCase());
    }
  });
}

export function pickBestDuplicateFile(files: ScannedFile[]): ScannedFile {
  return [...files].sort((a, b) => {
    const pxA = (a.width ?? 0) * (a.height ?? 0);
    const pxB = (b.width ?? 0) * (b.height ?? 0);
    if (pxB !== pxA) return pxB - pxA;
    if (b.sizeBytes !== a.sizeBytes) return b.sizeBytes - a.sizeBytes;
    return a.dateModifiedMs - b.dateModifiedMs;
  })[0];
}

export function hexHammingDistance(hexA: string, hexB: string): number {
  const a = BigInt(`0x${hexA}`);
  const b = BigInt(`0x${hexB}`);
  let x = a ^ b;
  let dist = 0;
  while (x > 0n) {
    x &= x - 1n;
    dist++;
  }
  return dist;
}

export function findDuplicateGroups(files: ScannedFile[]): DuplicateGroup[] {
  const groups: DuplicateGroup[] = [];
  const usedInExact = new Set<string>();

  // 1. Exact duplicates by sha1Mock + sizeBytes
  const byHash = new Map<string, ScannedFile[]>();
  for (const f of files) {
    if (!f.sha1Mock) continue;
    const key = `${f.sizeBytes}_${f.sha1Mock}`;
    const arr = byHash.get(key) ?? [];
    arr.push(f);
    byHash.set(key, arr);
  }
  for (const [key, list] of byHash.entries()) {
    if (list.length < 2) continue;
    const best = pickBestDuplicateFile(list);
    list.forEach((f) => usedInExact.add(f.id));
    groups.push({
      id: `exact_${key}`,
      isExact: true,
      files: list,
      bestFileId: best.id,
      potentialSavingsBytes: list.filter((f) => f.id !== best.id).reduce((s, f) => s + f.sizeBytes, 0),
    });
  }

  // 2. Similar photos by 64-bit dHash Hamming distance <= 8
  const candidates = files.filter((f) => f.dHashHex && !usedInExact.has(f.id));
  const visited = new Set<string>();
  for (let i = 0; i < candidates.length; i++) {
    const seed = candidates[i];
    if (visited.has(seed.id)) continue;
    visited.add(seed.id);
    const cluster: ScannedFile[] = [seed];
    for (let j = i + 1; j < candidates.length; j++) {
      const other = candidates[j];
      if (visited.has(other.id)) continue;
      if (hexHammingDistance(seed.dHashHex!, other.dHashHex!) <= 8) {
        cluster.push(other);
        visited.add(other.id);
      }
    }
    if (cluster.length >= 2) {
      const best = pickBestDuplicateFile(cluster);
      groups.push({
        id: `sim_${best.id}`,
        isExact: false,
        files: cluster,
        bestFileId: best.id,
        potentialSavingsBytes: cluster.filter((f) => f.id !== best.id).reduce((s, f) => s + f.sizeBytes, 0),
      });
    }
  }

  return groups.sort((a, b) => b.potentialSavingsBytes - a.potentialSavingsBytes);
}

const MS_PER_DAY = 24 * 60 * 60 * 1000;

export function daysRemainingInBin(entry: RecycleBinEntry, nowMs: number, overrideDays?: number): number {
  const retention = overrideDays ?? entry.retentionDays;
  const expiryMs = entry.deletedAtMs + retention * MS_PER_DAY;
  const diff = expiryMs - nowMs;
  if (diff <= 0) return 0;
  return Math.ceil(diff / MS_PER_DAY);
}

export function partitionRecycleBin(
  entries: RecycleBinEntry[],
  nowMs: number,
  overrideDays?: number,
): { active: RecycleBinEntry[]; expired: RecycleBinEntry[] } {
  const active: RecycleBinEntry[] = [];
  const expired: RecycleBinEntry[] = [];
  for (const entry of entries) {
    const retention = overrideDays ?? entry.retentionDays;
    if (nowMs >= entry.deletedAtMs + retention * MS_PER_DAY) {
      expired.push(entry);
    } else {
      active.push(entry);
    }
  }
  return { active, expired };
}
