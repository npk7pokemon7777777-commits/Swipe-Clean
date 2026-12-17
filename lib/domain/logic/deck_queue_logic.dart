import '../models/scanned_file.dart';

class DeckSwipeHistoryItem {
  const DeckSwipeHistoryItem({
    required this.file,
    required this.action,
    required this.previousIndex,
  });

  final ScannedFile file;
  final SwipeAction action;
  final int previousIndex;
}

class DeckState {
  const DeckState({
    required this.items,
    required this.currentIndex,
    required this.keptIds,
    required this.pendingDeleteIds,
    required this.skippedIds,
    this.cloudQueueIds = const {},
    required this.undoStack,
    required this.sessionFreedPotentialBytes,
  });

  final List<ScannedFile> items;
  final int currentIndex;
  final Set<String> keptIds;
  final Set<String> pendingDeleteIds;
  final Set<String> skippedIds;
  final Set<String> cloudQueueIds;
  final List<DeckSwipeHistoryItem> undoStack;
  final int sessionFreedPotentialBytes;

  bool get isCompleted => currentIndex >= items.length;
  bool get canUndo => undoStack.isNotEmpty;
  ScannedFile? get currentFile => isCompleted ? null : items[currentIndex];
  ScannedFile? get nextFile => currentIndex + 1 < items.length ? items[currentIndex + 1] : null;
  int get reviewedInDeck => currentIndex.clamp(0, items.length);

  DeckState copyWith({
    List<ScannedFile>? items,
    int? currentIndex,
    Set<String>? keptIds,
    Set<String>? pendingDeleteIds,
    Set<String>? skippedIds,
    Set<String>? cloudQueueIds,
    List<DeckSwipeHistoryItem>? undoStack,
    int? sessionFreedPotentialBytes,
  }) {
    return DeckState(
      items: items ?? this.items,
      currentIndex: currentIndex ?? this.currentIndex,
      keptIds: keptIds ?? this.keptIds,
      pendingDeleteIds: pendingDeleteIds ?? this.pendingDeleteIds,
      skippedIds: skippedIds ?? this.skippedIds,
      cloudQueueIds: cloudQueueIds ?? this.cloudQueueIds,
      undoStack: undoStack ?? this.undoStack,
      sessionFreedPotentialBytes: sessionFreedPotentialBytes ?? this.sessionFreedPotentialBytes,
    );
  }
}

class DeckQueueLogic {
  static List<ScannedFile> filterAndSort(
    List<ScannedFile> files, {
    required Set<String> keptIds,
    required Set<String> pendingDeleteIds,
    Set<String> cloudQueueIds = const {},
    required SortOption sort,
    required int minSizeBytes,
  }) {
    final filtered = files.where((f) {
      if (keptIds.contains(f.id)) return false;
      if (pendingDeleteIds.contains(f.id)) return false;
      if (cloudQueueIds.contains(f.id)) return false;
      if (minSizeBytes > 0 && f.sizeBytes < minSizeBytes) return false;
      return true;
    }).toList();

    filtered.sort((a, b) {
      switch (sort) {
        case SortOption.largestFirst:
          return b.sizeBytes.compareTo(a.sizeBytes);
        case SortOption.smallestFirst:
          return a.sizeBytes.compareTo(b.sizeBytes);
        case SortOption.newestFirst:
          return b.dateModifiedMs.compareTo(a.dateModifiedMs);
        case SortOption.oldestFirst:
          return a.dateModifiedMs.compareTo(b.dateModifiedMs);
        case SortOption.nameAsc:
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      }
    });

    return filtered;
  }

  static DeckState applySwipe(DeckState state, SwipeAction action) {
    final current = state.currentFile;
    if (current == null) return state;

    final nextKept = Set<String>.from(state.keptIds);
    final nextDelete = Set<String>.from(state.pendingDeleteIds);
    final nextSkipped = Set<String>.from(state.skippedIds);
    final nextCloud = Set<String>.from(state.cloudQueueIds);
    var freedPotential = state.sessionFreedPotentialBytes;

    switch (action) {
      case SwipeAction.keep:
        nextKept.add(current.id);
      case SwipeAction.delete:
        nextDelete.add(current.id);
        freedPotential += current.sizeBytes;
      case SwipeAction.skip:
        nextSkipped.add(current.id);
      case SwipeAction.moveToCloud:
        nextCloud.add(current.id);
        freedPotential += current.sizeBytes;
    }

    final historyItem = DeckSwipeHistoryItem(
      file: current,
      action: action,
      previousIndex: state.currentIndex,
    );

    return state.copyWith(
      currentIndex: state.currentIndex + 1,
      keptIds: nextKept,
      pendingDeleteIds: nextDelete,
      skippedIds: nextSkipped,
      cloudQueueIds: nextCloud,
      undoStack: [...state.undoStack, historyItem],
      sessionFreedPotentialBytes: freedPotential,
    );
  }

  static DeckState undoLastSwipe(DeckState state) {
    if (state.undoStack.isEmpty) return state;
    final nextStack = List<DeckSwipeHistoryItem>.from(state.undoStack);
    final last = nextStack.removeLast();

    final nextKept = Set<String>.from(state.keptIds);
    final nextDelete = Set<String>.from(state.pendingDeleteIds);
    final nextSkipped = Set<String>.from(state.skippedIds);
    final nextCloud = Set<String>.from(state.cloudQueueIds);
    var freedPotential = state.sessionFreedPotentialBytes;

    switch (last.action) {
      case SwipeAction.keep:
        nextKept.remove(last.file.id);
      case SwipeAction.delete:
        nextDelete.remove(last.file.id);
        freedPotential = (freedPotential - last.file.sizeBytes).clamp(0, 1 << 62);
      case SwipeAction.skip:
        nextSkipped.remove(last.file.id);
      case SwipeAction.moveToCloud:
        nextCloud.remove(last.file.id);
        freedPotential = (freedPotential - last.file.sizeBytes).clamp(0, 1 << 62);
    }

    return state.copyWith(
      currentIndex: last.previousIndex,
      keptIds: nextKept,
      pendingDeleteIds: nextDelete,
      skippedIds: nextSkipped,
      cloudQueueIds: nextCloud,
      undoStack: nextStack,
      sessionFreedPotentialBytes: freedPotential,
    );
  }
}
