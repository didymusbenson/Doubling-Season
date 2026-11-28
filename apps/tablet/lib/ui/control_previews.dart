import 'package:flutter/foundation.dart';

import '../domain/table_state.dart';

/// A presentation overlay, never a second source of persisted game state.
/// Replay only unacknowledged gestures on the latest committed value, in tap
/// order, so rapid reversals, clamping and a failed write reconcile correctly.
class ControlPreviews extends ChangeNotifier {
  final _entries = <String, (String, int, String, int Function(int))>{};
  bool _disposed = false;

  void begin(
    GameSession game,
    String id,
    String field,
    int Function(int) apply,
  ) {
    _entries[id] = (game.id, game.generation, field, apply);
    notifyListeners();
  }

  void finish(String id) {
    if (_disposed) return;
    _entries.remove(id);
    notifyListeners();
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
    _entries.clear();
    super.dispose();
  }
}
