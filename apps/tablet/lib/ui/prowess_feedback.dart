import '../domain/table_state.dart';
import '../state/table_controller.dart';
import 'control_previews.dart';

/// The board and utility viewer both affect the same seat's creature P/T.
/// Share only this transient projection; the serialized board is authoritative.
class ProwessFeedback {
  static final _byTable = Expando<Map<int, ControlPreviews>>();

  // One signal per physical seat. Do not retain a notifier per utility/game
  // forever, and do not rebuild another player's P/T when this seat changes.
  static ControlPreviews of(TableController table, PlayerState player) =>
      (_byTable[table] ??= {}).putIfAbsent(player.slot, ControlPreviews.new);

  static String field(PlayerState player, UtilityState utility) =>
      'prowess:${player.id}:${player.generation}:${utility.id}';
}
