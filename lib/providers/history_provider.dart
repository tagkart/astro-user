import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/history_api.dart';
import '../models/history_record.dart';

// ── State ─────────────────────────────────────────────────────────────────────
class HistoryState {
  final List<HistoryRecord> records;
  final String filter; // 'all' | 'audio' | 'chat'
  final bool isLoading;
  final String? error;

  const HistoryState({
    this.records = const [],
    this.filter = 'all',
    this.isLoading = false,
    this.error,
  });

  HistoryState copyWith({
    List<HistoryRecord>? records,
    String? filter,
    bool? isLoading,
    String? error,
    bool clearError = false,
  }) =>
      HistoryState(
        records: records ?? this.records,
        filter: filter ?? this.filter,
        isLoading: isLoading ?? this.isLoading,
        error: clearError ? null : (error ?? this.error),
      );

  // Totals for summary chips
  double get totalSpent => records
      .where((r) => !r.isMissed)
      .fold(0, (sum, r) => sum + r.totalCharged);
  int get totalMinutes => records
      .where((r) => !r.isMissed)
      .fold(0, (sum, r) => sum + r.billedMinutes);

  /// Total time of all sessions in seconds (exact when the server sends it).
  int get totalSeconds => records.where((r) => !r.isMissed).fold(
      0,
      (sum, r) =>
          sum +
          (r.hasBreakdown ? r.durationSeconds : r.billedMinutes * 60));
}

// ── Notifier ──────────────────────────────────────────────────────────────────
class HistoryNotifier extends StateNotifier<HistoryState> {
  HistoryNotifier() : super(const HistoryState());

  /// Clear history (user side only)
  Future<bool> clearAll() async {
    try {
      await HistoryApi.instance.clearAll();
      state = state.copyWith(records: const []);
      return true;
    } catch (e) {
      state = state.copyWith(error: e.toString());
      return false;
    }
  }

  /// Clear only the call history ('audio') or only the chat history ('chat').
  Future<bool> clearType(String kind) async {
    try {
      await HistoryApi.instance.clear(kind);
      // Drop the cleared kind from the list; the other kind stays.
      final keep = state.records
          .where((r) => kind == 'audio' ? r.isChat : !r.isChat)
          .toList();
      state = state.copyWith(records: keep);
      return true;
    } catch (e) {
      state = state.copyWith(error: e.toString());
      return false;
    }
  }

  /// [silent]: keep the list on screen while it refreshes (no spinner), unless
  /// there is nothing to show yet.
  Future<void> fetch({String? filter, bool silent = false}) async {
    final f = filter ?? state.filter;
    state = state.copyWith(
        isLoading: !silent || state.records.isEmpty,
        clearError: true,
        filter: f);
    try {
      final type = f == 'all' ? null : f;
      final records = await HistoryApi.instance.fetch(type: type);
      state = state.copyWith(records: records, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  void setFilter(String filter) {
    if (filter == state.filter) return;
    fetch(filter: filter);
  }

  void clearError() {
    state = state.copyWith(clearError: true);
  }
}

// ── Provider ──────────────────────────────────────────────────────────────────
final historyProvider =
    StateNotifierProvider<HistoryNotifier, HistoryState>(
  (_) => HistoryNotifier(),
);
