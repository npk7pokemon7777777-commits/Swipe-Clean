import 'package:flutter_test/flutter_test.dart';
import 'package:swipeclean/domain/logic/deck_queue_logic.dart';
import 'package:swipeclean/domain/models/scanned_file.dart';

void main() {
  ScannedFile makeFile(String id, int size, int dateMs) {
    return ScannedFile(
      id: id,
      contentUri: null,
      path: '/storage/emulated/0/Download/$id.bin',
      name: '$id.bin',
      sizeBytes: size,
      dateModifiedMs: dateMs,
      mimeType: 'application/octet-stream',
      category: MediaCategory.downloads,
      appSource: AppSource.downloads,
    );
  }

  test('filterAndSort excludes kept/pending files and applies size filter + sort', () {
    final files = [
      makeFile('small', 5 * 1024 * 1024, 1000),
      makeFile('medium', 20 * 1024 * 1024, 2000),
      makeFile('large', 150 * 1024 * 1024, 3000),
      makeFile('kept', 300 * 1024 * 1024, 4000),
    ];

    final result = DeckQueueLogic.filterAndSort(
      files,
      keptIds: {'kept'},
      pendingDeleteIds: const {},
      sort: SortOption.largestFirst,
      minSizeBytes: 10 * 1024 * 1024,
    );

    expect(result.map((e) => e.id).toList(), ['large', 'medium']);
  });

  test('unlimited undo restores keep, delete, and skip swipes in reverse order', () {
    final files = [
      makeFile('1', 1000, 1),
      makeFile('2', 2000, 2),
      makeFile('3', 3000, 3),
    ];

    var state = DeckState(
      items: files,
      currentIndex: 0,
      keptIds: const {},
      pendingDeleteIds: const {},
      skippedIds: const {},
      undoStack: const [],
      sessionFreedPotentialBytes: 0,
    );

    state = DeckQueueLogic.applySwipe(state, SwipeAction.delete); // 1 -> delete
    state = DeckQueueLogic.applySwipe(state, SwipeAction.keep); // 2 -> keep
    state = DeckQueueLogic.applySwipe(state, SwipeAction.skip); // 3 -> skip

    expect(state.isCompleted, true);
    expect(state.pendingDeleteIds, {'1'});
    expect(state.keptIds, {'2'});
    expect(state.skippedIds, {'3'});
    expect(state.sessionFreedPotentialBytes, 1000);

    state = DeckQueueLogic.undoLastSwipe(state);
    expect(state.currentFile?.id, '3');
    expect(state.skippedIds, isEmpty);

    state = DeckQueueLogic.undoLastSwipe(state);
    expect(state.currentFile?.id, '2');
    expect(state.keptIds, isEmpty);

    state = DeckQueueLogic.undoLastSwipe(state);
    expect(state.currentFile?.id, '1');
    expect(state.pendingDeleteIds, isEmpty);
    expect(state.sessionFreedPotentialBytes, 0);
    expect(state.canUndo, false);
  });

  test('moveToCloud queues file and undo restores it without marking kept or pending delete', () {
    final files = [
      makeFile('cloud1', 5000, 10),
      makeFile('next2', 3000, 20),
    ];

    var state = DeckState(
      items: files,
      currentIndex: 0,
      keptIds: const {},
      pendingDeleteIds: const {},
      skippedIds: const {},
      cloudQueueIds: const {},
      undoStack: const [],
      sessionFreedPotentialBytes: 0,
    );

    state = DeckQueueLogic.applySwipe(state, SwipeAction.moveToCloud);
    expect(state.cloudQueueIds, {'cloud1'});
    expect(state.keptIds, isEmpty);
    expect(state.pendingDeleteIds, isEmpty);
    expect(state.currentFile?.id, 'next2');

    final filtered = DeckQueueLogic.filterAndSort(
      files,
      keptIds: state.keptIds,
      pendingDeleteIds: state.pendingDeleteIds,
      cloudQueueIds: state.cloudQueueIds,
      sort: SortOption.largestFirst,
      minSizeBytes: 0,
    );
    expect(filtered.map((f) => f.id).toList(), ['next2']);

    state = DeckQueueLogic.undoLastSwipe(state);
    expect(state.cloudQueueIds, isEmpty);
    expect(state.currentFile?.id, 'cloud1');
    expect(state.sessionFreedPotentialBytes, 0);
  });
}
