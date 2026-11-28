import 'dart:async';

import 'package:flutter/foundation.dart';

import '../domain/table_state.dart';

/// A presentation overlay, never a second source of persisted game state.
/// Replay only unacknowledged gestures on the latest committed value, in tap
/// order, so rapid reversals, clamping and a failed write reconcile correctly.
class ControlPreviews extends ChangeNotifier {
  final _entries = <String, (String, int, String, int Function(int))>{};
  bool _disposed = false;
  final _signals = <String, ValueNotifier<int>>{};
  final _bursts = <String, Set<String>>{};
  final _expiry = <String, Timer>{};

  Listenable watch(String field) =>
      _signals.putIfAbsent(field, () => ValueNotifier(0));

  void _changed(String field) {
    final signal = _signals[field];
    if (signal != null) signal.value++;
    notifyListeners();
  }

  /// Only commands initiated during this control's gesture burst count. This
  /// keeps partners independent, and a failed or clamped gesture contributes
  /// exactly its effective amount (never the originally requested delta).
  int? burstDelta(GameSession game, String field, int durable) {
    final ids = _bursts[field];
    if (ids == null) return null;
    var value = durable, delta = 0;
    final outstanding = {...ids};
    for (final e in _entries.entries) {
      final (scope, generation, key, apply) = e.value;
      if (key != field ||
          scope != game.id ||
          generation != game.generation ||
          game.completedCommandIds.contains(e.key)) {
        continue;
      }
      final next = apply(value);
      if (outstanding.remove(e.key)) delta += next - value;
      value = next;
    }
    if (outstanding.isNotEmpty) {
      for (final entry in game.history.reversed) {
        for (final cmd in entry.commands.reversed) {
          if (outstanding.remove(cmd.id) && !entry.undone) {
            delta += cmd.delta ?? 0;
          }
        }
        if (outstanding.isEmpty) break;
      }
    }
    return delta == 0 ? null : delta;
  }

  void begin(
    GameSession game,
    String id,
    String field,
    int Function(int) apply, {
    Duration? burstWindow,
  }) {
    _entries[id] = (game.id, game.generation, field, apply);
    if (burstWindow != null) {
      (_bursts[field] ??= {}).add(id);
      _expiry.remove(field)?.cancel();
      _expiry[field] = Timer(burstWindow, () {
        _expiry.remove(field);
        _bursts.remove(field);
        _changed(field);
      });
    }
    _changed(field);
  }

  void finish(String id) {
    if (_disposed) return;
    final entry = _entries.remove(id);
    if (entry != null) _changed(entry.$3);
  }

  int value(GameSession game, String field, int durable) {
    var result = durable;
    for (final entry in _entries.entries) {
      final (scope, generation, key, apply) = entry.value;
      if (scope == game.id &&
          generation == game.generation &&
          key == field &&
          !game.completedCommandIds.contains(entry.key)) {
        result = apply(result);
      }
    }
    return result;
  }

  @override
  void dispose() {
    _disposed = true;
    for (final timer in _expiry.values) {
      timer.cancel();
    }
    for (final signal in _signals.values) {
      signal.dispose();
    }
    _entries.clear();
    super.dispose();
  }
}
