import test from 'node:test';
import assert from 'node:assert/strict';
import {
  DEFAULT_CLOUD_FOLDERS,
  buildCloudFolderPath,
  detectAppSource,
  filterAndSortDeck,
  findDuplicateGroups,
  formatBytes,
  groupFilesByMonth,
  listCloudFoldersForParent,
  partitionRecycleBin,
  daysRemainingInBin,
  type ScannedFile,
  type RecycleBinEntry,
} from './swipecleanLogic';

const sampleFile = (overrides: Partial<ScannedFile>): ScannedFile => ({
  id: 'id_1',
  name: 'file.jpg',
  path: '/storage/emulated/0/DCIM/Camera/file.jpg',
  sizeBytes: 1024 * 1024,
  dateModifiedMs: Date.UTC(2026, 2, 10),
  mimeType: 'image/jpeg',
  category: 'Photos',
  appSource: 'Camera',
  ...overrides,
});

test('detectAppSource maps WhatsApp, Telegram, Instagram, Screenshots, Camera, Downloads', () => {
  assert.equal(
    detectAppSource('/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Voice Notes/PTT.opus'),
    'WhatsApp Voice Notes',
  );
  assert.equal(
    detectAppSource('/storage/emulated/0/Android/media/com.whatsapp/WhatsApp/Media/WhatsApp Images/IMG.jpg'),
    'WhatsApp Images',
  );
  assert.equal(
    detectAppSource('/storage/emulated/0/Telegram/Telegram Video/clip.mp4'),
    'Telegram',
  );
  assert.equal(
    detectAppSource('/storage/emulated/0/Pictures/Instagram/post.jpg'),
    'Instagram',
  );
  assert.equal(
    detectAppSource('/storage/emulated/0/Pictures/Screenshots/shot.png'),
    'Screenshots',
  );
  assert.equal(
    detectAppSource('/storage/emulated/0/DCIM/Camera/PXL.jpg'),
    'Camera',
  );
  assert.equal(
    detectAppSource('/storage/emulated/0/Download/installer.apk'),
    'Downloads',
  );
});

test('groupFilesByMonth sorts newest first and totals file sizes', () => {
  const groups = groupFilesByMonth([
    sampleFile({ id: '1', dateModifiedMs: Date.UTC(2026, 0, 12), sizeBytes: 500 }),
    sampleFile({ id: '2', dateModifiedMs: Date.UTC(2026, 2, 5), sizeBytes: 1200 }),
    sampleFile({ id: '3', dateModifiedMs: Date.UTC(2026, 2, 22), sizeBytes: 800 }),
  ]);

  assert.equal(groups.length, 2);
  assert.equal(groups[0].label, 'March 2026');
  assert.equal(groups[0].files.length, 2);
  assert.equal(groups[0].totalSizeBytes, 2000);
  assert.equal(groups[1].label, 'January 2026');
});

test('filterAndSortDeck excludes kept/pending/cloud/skipped and sorts largestFirst', () => {
  const items = filterAndSortDeck(
    [
      sampleFile({ id: 'a', sizeBytes: 15 * 1024 * 1024 }),
      sampleFile({ id: 'b', sizeBytes: 60 * 1024 * 1024 }),
      sampleFile({ id: 'c', sizeBytes: 5 * 1024 * 1024 }),
      sampleFile({ id: 'kept', sizeBytes: 200 * 1024 * 1024 }),
      sampleFile({ id: 'cloud1', sizeBytes: 250 * 1024 * 1024 }),
    ],
    {
      keptIds: new Set(['kept']),
      pendingIds: new Set(),
      cloudIds: new Set(['cloud1']),
      sort: 'largestFirst',
      minSizeBytes: 10 * 1024 * 1024,
    },
  );
  assert.deepEqual(items.map((x) => x.id), ['b', 'a']);
});

test('findDuplicateGroups detects exact hashes and similar dHash clusters picking highest resolution', () => {
  const groups = findDuplicateGroups([
    sampleFile({ id: 'e1', sizeBytes: 4000, sha1Mock: 'abc', width: 1000, height: 1000, dateModifiedMs: 100 }),
    sampleFile({ id: 'e2', sizeBytes: 4000, sha1Mock: 'abc', width: 1000, height: 1000, dateModifiedMs: 200 }),
    sampleFile({ id: 's1', sizeBytes: 1200, dHashHex: '0000ffff0000ffff', width: 1000, height: 1000 }),
    sampleFile({ id: 's2', sizeBytes: 2400, dHashHex: '0000ffff0000fffc', width: 4000, height: 3000 }),
    sampleFile({ id: 'other', sizeBytes: 2000, dHashHex: 'ffff0000ffff0000', width: 2000, height: 2000 }),
  ]);

  assert.equal(groups.length, 2);
  const exact = groups.find((g) => g.isExact);
  const similar = groups.find((g) => !g.isExact);
  assert.ok(exact);
  assert.ok(similar);
  assert.equal(exact.bestFileId, 'e1');
  assert.equal(similar.bestFileId, 's2');
});

test('partitionRecycleBin auto-purges entries past 30 days', () => {
  const now = Date.UTC(2026, 3, 1);
  const dayMs = 24 * 60 * 60 * 1000;
  const entries: RecycleBinEntry[] = [
    { id: 'fresh', file: sampleFile({ id: 'fresh' }), deletedAtMs: now - 10 * dayMs, retentionDays: 30 },
    { id: 'expired', file: sampleFile({ id: 'expired' }), deletedAtMs: now - 32 * dayMs, retentionDays: 30 },
  ];

  assert.equal(daysRemainingInBin(entries[0], now), 20);
  assert.equal(daysRemainingInBin(entries[1], now), 0);
  const result = partitionRecycleBin(entries, now);
  assert.deepEqual(result.active.map((e) => e.id), ['fresh']);
  assert.deepEqual(result.expired.map((e) => e.id), ['expired']);
  assert.equal(formatBytes(1536 * 1024), '1.5 MB');
});

test('cloud folder helpers list children and build nested paths for Google Drive and OneDrive', () => {
  const rootGoogle = listCloudFoldersForParent(DEFAULT_CLOUD_FOLDERS, 'google', '');
  assert.equal(rootGoogle.some((f) => f.name === 'Pictures'), true);
  assert.equal(rootGoogle.some((f) => f.name === '2026'), false);

  const nestedGoogle = listCloudFoldersForParent(DEFAULT_CLOUD_FOLDERS, 'google', 'g_pics');
  assert.deepEqual(nestedGoogle.map((f) => f.name), ['2026']);

  assert.equal(buildCloudFolderPath(DEFAULT_CLOUD_FOLDERS, 'google', ''), 'My Drive');
  assert.equal(
    buildCloudFolderPath(DEFAULT_CLOUD_FOLDERS, 'google', 'g_pics_2026'),
    'My Drive / Pictures / 2026',
  );
  assert.equal(
    buildCloudFolderPath(DEFAULT_CLOUD_FOLDERS, 'microsoft', 'm_roll'),
    'OneDrive / Pictures / Camera Roll',
  );
});
