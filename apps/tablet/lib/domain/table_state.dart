import 'dart:convert';

import 'package:uuid/uuid.dart';

String newEntityId() => const Uuid().v4();

Map<String, dynamic> jsonMap(dynamic value) =>
    Map<String, dynamic>.from(value as Map);

/// Detach JSON data without materializing and parsing a large intermediate
/// string. History inverses can contain entire token lists; doing a JSON round
/// trip for every tap substantially grows the main-isolate workload as a game
/// and its archives accumulate. Keep the original codec as a compatibility
/// fallback for extension objects, invalid numbers, keys and cyclic inputs.
Map<String, dynamic> cloneJson(Map<String, dynamic> value) =>
    cloneJsonValue(value) as Map<String, dynamic>;

dynamic cloneJsonValue(dynamic value) {
  try {
    return _cloneJsonTree(value, Set<Object>.identity());
  } on _NeedsJsonCodec {
    return jsonDecode(jsonEncode(value));
  }
}

class _NeedsJsonCodec implements Exception {
  const _NeedsJsonCodec();
}

dynamic _cloneJsonTree(dynamic value, Set<Object> ancestors) {
  if (value == null ||
      value is bool ||
      value is int ||
      value is String ||
      (value is double && value.isFinite)) {
    return value;
  }
  if (value is Map || value is List) {
    if (!ancestors.add(value)) throw const _NeedsJsonCodec();
    try {
      if (value is List) {
        return <dynamic>[
          for (final child in value) _cloneJsonTree(child, ancestors),
        ];
      }
      if (value is Map<String, dynamic>) {
        return <String, dynamic>{
          for (final entry in value.entries)
            entry.key: _cloneJsonTree(entry.value, ancestors),
        };
      }
    } finally {
      ancestors.remove(value);
    }
  }
  throw const _NeedsJsonCodec();
}

Map<String, int> _ints(dynamic value) => (value as Map? ?? {}).map(
  (key, value) => MapEntry(key as String, value as int),
);
Map<String, String> _strings(dynamic value) => (value as Map? ?? {}).map(
  (key, value) => MapEntry(key as String, value as String),
);
List<T> _objects<T>(dynamic value, T Function(Map<String, dynamic>) parse) =>
    (value as List? ?? []).map((item) => parse(jsonMap(item))).toList();

/// Independent product state. No phone Hive boxes or persisted adapters are used.
class TabletState {
  // Schema 1 was used by both 2–4 and 2–6 player writers. Schema 2 is an
  // explicit reader boundary, not a change to original-app Hive adapters.
  static const currentSchemaVersion = 2;
  static const maximumPlayers = 6;
  static const seatColors = [
    0xffd7bd78,
    0xff83b7ce,
    0xffb498ca,
    0xff92bc91,
    0xffd99a83,
    0xff87beb8,
  ];
  int schemaVersion;
  List<SeatProfile> profiles;
  GameSession session;
  List<GameArchive> archives;
  List<Map<String, dynamic>> decks;
  Map<String, dynamic> settings;
  Map<String, dynamic> library;

  TabletState({
    this.schemaVersion = currentSchemaVersion,
    required this.profiles,
    required this.session,
    List<GameArchive>? archives,
    List<Map<String, dynamic>>? decks,
    Map<String, dynamic>? settings,
    Map<String, dynamic>? library,
  }) : archives = archives ?? [],
       decks = decks ?? [],
       settings = settings ?? {},
       library = library ?? {};

  factory TabletState.initial() {
    final profiles = List.generate(
      4,
      (index) => SeatProfile(
        id: newEntityId(),
        name: 'Player ${index + 1}',
        color: seatColors[index],
      ),
    );
    return TabletState(
      profiles: profiles,
      session: GameSession(
        id: newEntityId(),
        players: List.generate(
          4,
          (index) => PlayerState(
            id: newEntityId(),
            seatId: profiles[index].id,
            slot: index,
            utilities: defaultUtilities(),
          ),
        ),
      ),
    );
  }

  factory TabletState.fromJson(Map<String, dynamic> json) => TabletState(
    schemaVersion: json['schemaVersion'] as int,
    profiles: _objects(json['profiles'], SeatProfile.fromJson),
    session: GameSession.fromJson(jsonMap(json['session'])),
    archives: _objects(json['archives'], GameArchive.fromJson),
    decks: _objects(json['decks'], (value) => value),
    settings: jsonMap(json['settings'] ?? {}),
    library: jsonMap(json['library'] ?? {}),
  );

  Map<String, dynamic> toJson() => {
    'schemaVersion': schemaVersion,
    'profiles': profiles.map((value) => value.toJson()).toList(),
    'session': session.toJson(),
    'archives': archives.map((value) => value.toJson()).toList(),
    'decks': decks,
    'settings': settings,
    'library': library,
  };
  TabletState copy() => TabletState(
    schemaVersion: schemaVersion,
    profiles: profiles.map((profile) => profile.copy()).toList(),
    session: session.copy(),
    archives: archives.map((archive) => archive.copy()).toList(),
    decks: decks.map(cloneJson).toList(),
    settings: cloneJson(settings),
    library: cloneJson(library),
  );
}

class SeatProfile {
  String id;
  String name;
  int color;
  String? artworkUrl;
  SeatProfile({
    required this.id,
    required this.name,
    this.color = 0xffd7bd78,
    this.artworkUrl,
  });
  factory SeatProfile.fromJson(Map<String, dynamic> json) => SeatProfile(
    id: json['id'] as String,
    name: json['name'] as String,
    color: json['color'] as int,
    artworkUrl: json['artworkUrl'] as String?,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'color': color,
    'artworkUrl': artworkUrl,
  };
  SeatProfile copy() => SeatProfile.fromJson(toJson());
}

/// The stable seat profile a phone follows. This is a view preference only.
const phoneSeatPreference = 'phoneFocusedSeatId';

/// App-local phone presentation setting, shared across the seats it can show.
const phoneHideLifePreference = 'phoneHideLifeTracker';

class GameSession {
  String id;
  int generation;
  int revision;
  int startingLife;
  DateTime startedAt;
  List<PlayerState> players;
  List<CommanderSource> commanders;
  String? monarchPlayerId;
  String dayNight;
  List<HistoryEntry> history;
  List<String> completedCommandIds;
  int profileUndoProtectedThroughRevision;
  GameSession({
    required this.id,
    this.generation = 1,
    this.revision = 0,
    this.startingLife = 40,
    DateTime? startedAt,
    required this.players,
    List<CommanderSource>? commanders,
    this.monarchPlayerId,
    this.dayNight = 'neither',
    List<HistoryEntry>? history,
    List<String>? completedCommandIds,
    this.profileUndoProtectedThroughRevision = 0,
  }) : startedAt = startedAt ?? DateTime.now().toUtc(),
       commanders = commanders ?? [],
       history = history ?? [],
       completedCommandIds = completedCommandIds ?? [];

  /// Physical rows from the top of the display to the bottom. Legacy corner
  /// slots retain their meaning; additional seats occupy the long-edge middles.
  /// Three-player layouts preserve their empty corner, while five players use
  /// two full-width top seats and three bottom seats (no empty sixth region).
  List<List<PlayerState?>> get seatRows => seatRowsFor(players);

  static List<List<PlayerState?>> seatRowsFor(List<PlayerState> players) {
    PlayerState? at(int slot) {
      for (final player in players) {
        if (player.slot == slot) return player;
      }
      return null;
    }

    if (players.length == 2) {
      return [
        [players[1]],
        [players[0]],
      ];
    }
    return [
      [at(1), if (players.length == 6) at(5), at(2)],
      [at(0), if (players.length >= 5) at(4), at(3)],
    ];
  }

  /// Board content and focused controls must face the same physical player.
  int quarterTurnsFor(PlayerState player) =>
      quarterTurnsForPlayer(players, player);

  static int quarterTurnsForPlayer(
    List<PlayerState> players,
    PlayerState player,
  ) => players.length == 2
      ? (players.first.id == player.id ? 0 : 2)
      : ({1, 2, 5}.contains(player.slot) ? 2 : 0);

  /// Unconfigured owners remain visible without writing setup or history.
  List<CommanderSource> get commanderTrackingSources => [
    for (final owner in players)
      ...(() {
        final configured = commanders
            .where((s) => s.ownerPlayerId == owner.id)
            .toList();
        return configured.isNotEmpty
            ? configured.where((source) => source.active).toList()
            : [
                CommanderSource(
                  id: 'default-commander:${owner.id}',
                  ownerPlayerId: owner.id,
                  name: 'Commander',
                ),
              ];
      })(),
  ];

  bool hasPartner(String playerId) =>
      commanders
          .where((source) => source.ownerPlayerId == playerId && source.active)
          .length >=
      2;

  int seatNumber(PlayerState player) => players.length == 2
      ? players.indexWhere((seat) => seat.id == player.id) + 1
      : player.slot + 1;

  PlayerState player(String id) => players.firstWhere(
    (value) => value.id == id,
    orElse: () => throw StateError('That player is no longer in this game.'),
  );
  factory GameSession.fromJson(Map<String, dynamic> json) => GameSession(
    id: json['id'] as String,
    generation: json['generation'] as int,
    revision: json['revision'] as int,
    startingLife: json['startingLife'] as int,
    startedAt: DateTime.parse(json['startedAt'] as String),
    players: _objects(json['players'], PlayerState.fromJson),
    commanders: _objects(json['commanders'], CommanderSource.fromJson),
    monarchPlayerId: json['monarchPlayerId'] as String?,
    dayNight: json['dayNight'] as String,
    history: _objects(json['history'], HistoryEntry.fromJson),
    completedCommandIds: (json['completedCommandIds'] as List? ?? [])
        .cast<String>(),
    profileUndoProtectedThroughRevision:
        json['profileUndoProtectedThroughRevision'] as int? ?? 0,
  );
  Map<String, dynamic> toJson({bool includeHistory = true}) => {
    'id': id,
    'generation': generation,
    'revision': revision,
    'startingLife': startingLife,
    'startedAt': startedAt.toIso8601String(),
    'players': players.map((value) => value.toJson()).toList(),
    'commanders': commanders.map((value) => value.toJson()).toList(),
    'monarchPlayerId': monarchPlayerId,
    'dayNight': dayNight,
    if (includeHistory)
      'history': history.map((value) => value.toJson()).toList(),
    'completedCommandIds': completedCommandIds,
    'profileUndoProtectedThroughRevision': profileUndoProtectedThroughRevision,
  };
  GameSession copy() => GameSession(
    id: id,
    generation: generation,
    revision: revision,
    startingLife: startingLife,
    startedAt: startedAt,
    players: players.map((player) => player.copy()).toList(),
    commanders: commanders.map((source) => source.copy()).toList(),
    monarchPlayerId: monarchPlayerId,
    dayNight: dayNight,
    history: history.map((entry) => entry.copy()).toList(),
    completedCommandIds: List.of(completedCommandIds),
    profileUndoProtectedThroughRevision: profileUndoProtectedThroughRevision,
  );
}

class PlayerState {
  /// Visibility is presentation only. Set the live tracker to zero to end the
  /// effect, even if its card is currently hidden.
  int get prowessBonus =>
      utilities
          .where((utility) => utility.kind == UtilityState.prowessKind)
          .firstOrNull
          ?.value ??
      0;

  String id;
  String seatId;
  int slot;
  int generation;
  int life;
  Map<String, int> counters;
  bool citysBlessing;
  Map<String, int> commanderDamage;
  List<TokenState> tokens;
  List<UtilityState> utilities;
  Map<String, int> mana;
  Set<String> manaLocks;
  List<ModifierSource> rules;
  Map<String, String> artPreferences;
  bool summoningSicknessEnabled;
  PlayerState({
    required this.id,
    required this.seatId,
    required this.slot,
    this.generation = 1,
    this.life = 40,
    Map<String, int>? counters,
    this.citysBlessing = false,
    Map<String, int>? commanderDamage,
    List<TokenState>? tokens,
    List<UtilityState>? utilities,
    Map<String, int>? mana,
    Set<String>? manaLocks,
    List<ModifierSource>? rules,
    Map<String, String>? artPreferences,
    this.summoningSicknessEnabled = true,
  }) : counters =
           counters ??
           {'energy': 0, 'poison': 0, 'experience': 0, 'radiation': 0},
       commanderDamage = commanderDamage ?? {},
       tokens = tokens ?? [],
       utilities = utilities ?? [],
       mana = mana ?? {for (final color in manaColors) color: 0},
       manaLocks = manaLocks ?? {},
       rules = rules ?? [],
       artPreferences = artPreferences ?? {};
  static const manaColors = ['W', 'U', 'B', 'R', 'G', 'C'];
  List<String> get warnings => [
    if (life <= 0) 'Life is $life',
    if ((counters['poison'] ?? 0) >= 10) '10 or more poison counters',
    if (commanderDamage.values.any((value) => value >= 21))
      '21 or more damage from one commander',
  ];
  factory PlayerState.fromJson(Map<String, dynamic> json) => PlayerState(
    id: json['id'] as String,
    seatId: json['seatId'] as String,
    slot: json['slot'] as int,
    generation: json['generation'] as int,
    life: json['life'] as int,
    counters: _ints(json['counters']),
    citysBlessing: json['citysBlessing'] as bool,
    commanderDamage: _ints(json['commanderDamage']),
    tokens: _objects(json['tokens'], TokenState.fromJson),
    utilities: _objects(json['utilities'], UtilityState.fromJson),
    mana: _ints(json['mana']),
    manaLocks: (json['manaLocks'] as List? ?? []).cast<String>().toSet(),
    rules: _objects(json['rules'], ModifierSource.fromJson),
    artPreferences: _strings(json['artPreferences']),
    summoningSicknessEnabled: json['summoningSicknessEnabled'] as bool? ?? true,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'seatId': seatId,
    'slot': slot,
    'generation': generation,
    'life': life,
    'counters': counters,
    'citysBlessing': citysBlessing,
    'commanderDamage': commanderDamage,
    'tokens': tokens.map((value) => value.toJson()).toList(),
    'utilities': utilities.map((value) => value.toJson()).toList(),
    'mana': mana,
    'manaLocks': manaLocks.toList(),
    'rules': rules.map((value) => value.toJson()).toList(),
    'artPreferences': artPreferences,
    'summoningSicknessEnabled': summoningSicknessEnabled,
  };
  PlayerState copy() => PlayerState.fromJson(cloneJson(toJson()));
}

class TokenState {
  String id;
  String definitionId;
  String name;
  String pt;
  String colors;
  String type;
  String abilities;
  int amount;
  int tapped;
  int summoningSick;
  int plusOneCounters;
  int minusOneCounters;
  Map<String, int> counters;
  String? artworkUrl;
  String? artworkSet;
  List<Map<String, dynamic>> artworkOptions;
  Map<String, dynamic> extra;
  TokenState({
    required this.id,
    this.definitionId = '',
    this.name = 'Token',
    this.pt = '',
    this.colors = '',
    this.type = '',
    this.abilities = '',
    this.amount = 0,
    this.tapped = 0,
    this.summoningSick = 0,
    this.plusOneCounters = 0,
    this.minusOneCounters = 0,
    Map<String, int>? counters,
    this.artworkUrl,
    this.artworkSet,
    List<Map<String, dynamic>>? artworkOptions,
    Map<String, dynamic>? extra,
  }) : counters = counters ?? {},
       artworkOptions = artworkOptions ?? [],
       extra = extra ?? {};
  bool get hasPowerToughness => pt.trim().isNotEmpty;
  bool get isEmblem =>
      name.toLowerCase().contains('emblem') ||
      type.toLowerCase().contains('emblem') ||
      abilities.toLowerCase().contains('emblem');
  bool get hasHaste =>
      RegExp(r'\bhaste\b', caseSensitive: false).hasMatch(abilities);
  int get untapped => amount - tapped;
  int get netPlusOneCounters => plusOneCounters - minusOneCounters;
  // The leading type line, not a subtype or a user-entered P/T, determines
  // eligibility. This includes artifact/enchantment creatures and Vehicles
  // whose token type has actually been changed to Creature.
  bool get _getsProwess {
    final types = type.split(RegExp(r'[—–]|\s+-\s+')).first.trim();
    if (RegExp(r'\bemblem\b', caseSensitive: false).hasMatch(types)) {
      return false;
    }
    return RegExp(r'\bcreature\b', caseSensitive: false).hasMatch(types) ||
        (types.isEmpty && hasPowerToughness && !isEmblem);
  }

  int _statDelta(String counter, int prowess) =>
      netPlusOneCounters +
      (counters[counter] ?? 0) +
      (prowess != 0 && _getsProwess ? prowess : 0);

  bool hasModifiedStats(int prowess) =>
      netPlusOneCounters != 0 ||
      (counters['+1/+0'] ?? 0) != 0 ||
      (counters['+0/+1'] ?? 0) != 0 ||
      (prowess != 0 && _getsProwess);

  BigInt? effectivePower(int prowess) {
    final base = BigInt.tryParse(pt.split('/').first.trim());
    return base == null
        ? null
        : base + BigInt.from(_statDelta('+1/+0', prowess));
  }

  String effectivePowerToughness(int prowess) {
    final parts = pt.split('/');
    if (parts.length != 2) return pt;
    String stat(String base, String counter) {
      final change = _statDelta(counter, prowess);
      final number = BigInt.tryParse(base.trim());
      if (number != null) return '${number + BigInt.from(change)}';
      if (change == 0) return base;
      return change > 0 ? '$base+$change' : '$base$change';
    }

    return '${stat(parts[0], '+1/+0')}/${stat(parts[1], '+0/+1')}';
  }

  factory TokenState.fromJson(Map<String, dynamic> json) => TokenState(
    id: json['id'] as String,
    definitionId: json['definitionId'] as String? ?? '',
    name: json['name'] as String,
    pt: json['pt'] as String? ?? '',
    colors: json['colors'] as String? ?? '',
    type: json['type'] as String? ?? '',
    abilities: json['abilities'] as String? ?? '',
    amount: json['amount'] as int,
    tapped: json['tapped'] as int? ?? 0,
    summoningSick: json['summoningSick'] as int? ?? 0,
    plusOneCounters: json['plusOneCounters'] as int? ?? 0,
    minusOneCounters: json['minusOneCounters'] as int? ?? 0,
    counters: _ints(json['counters']),
    artworkUrl: json['artworkUrl'] as String?,
    artworkSet: json['artworkSet'] as String?,
    artworkOptions: _objects(json['artworkOptions'], (value) => value),
    extra: jsonMap(json['extra'] ?? {}),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'definitionId': definitionId,
    'name': name,
    'pt': pt,
    'colors': colors,
    'type': type,
    'abilities': abilities,
    'amount': amount,
    'tapped': tapped,
    'summoningSick': summoningSick,
    'plusOneCounters': plusOneCounters,
    'minusOneCounters': minusOneCounters,
    'counters': counters,
    'artworkUrl': artworkUrl,
    'artworkSet': artworkSet,
    'artworkOptions': artworkOptions,
    'extra': extra,
  };
  TokenState copy() => TokenState.fromJson(cloneJson(toJson()));
}

class UtilityState {
  static const ringKind = 'the_ring';
  static const prowessKind = 'prowess';
  static const speedKind = 'speed';
  static const speedStart = 0;
  static const speedMax = 4;
  static const speedDescription = 'Manually track speed from 0 to 4.';

  static String speedDescriptionFor(String saved) =>
      saved == 'Manually track speed from 1 to 4.' ? speedDescription : saved;

  // Mendicant Core, Guidelight (DFT 213), by Zezhou Chen.
  static const speedArtworkUrl =
      'https://cards.scryfall.io/art/front/f/4/f434b103-490f-424e-a0a1-efb1b931c8e6.webp?1783907856';

  String formatValue(int value) =>
      kind == speedKind && value == speedMax ? 'Max Speed!' : '$value';

  // Bria, Riptide Rogue (BLB 379), by Borja Pindado.
  static const prowessArtworkUrl =
      'https://cards.scryfall.io/art/front/3/9/390c96b3-68da-4a42-89ab-d9ccc79ce0dd.webp?1783910745';

  // The One Ring (LTR 246). The art source contains no card frame or text.
  static const ringArtworkUrl =
      'https://cards.scryfall.io/art/front/d/5/d5806e68-1054-458e-866d-1f2470f682b2.webp?1790212038';
  static const _oldRingArtworkUrl =
      'https://cards.scryfall.io/large/front/7/2/7215460e-8c06-47d0-94e5-d1832d0218af.jpg';

  // Storm Crow (POR 69) and Black Lotus (LEA 232), both text-free crops.
  static const stormArtworkUrl =
      'https://cards.scryfall.io/art/front/d/f/dfe87b59-b456-4532-a695-0dea3110d878.webp?1783946835';
  static const manaPoolArtworkUrl =
      'https://cards.scryfall.io/art/front/b/0/b0faa7f2-b547-42c4-a810-839da50dadfe.webp?1783948669';
  static const _oldStormArtworkUrl =
      'https://cards.scryfall.io/large/front/e/c/ec17fa3c-9033-4eab-a236-3f0068595536.jpg?1674097527';

  static String? catalogArtworkUrlFor(String kind) => switch (kind) {
    ringKind => ringArtworkUrl,
    'storm_count' => stormArtworkUrl,
    prowessKind => prowessArtworkUrl,
    speedKind => speedArtworkUrl,
    'mana_pool' => manaPoolArtworkUrl,
    _ => null,
  };

  bool get hasStockArtworkFallback =>
      kind == 'storm_count' || kind == 'mana_pool';

  String id;
  String kind;
  String name;
  String description;
  int value;
  int defaultValue;
  bool isActive;
  bool visible;
  String colors;
  String? artworkUrl;
  Map<String, dynamic> configuration;
  UtilityState({
    required this.id,
    this.kind = 'tracker',
    this.name = 'Tracker',
    this.description = '',
    this.value = 0,
    this.defaultValue = 0,
    this.isActive = false,
    this.visible = true,
    this.colors = '',
    this.artworkUrl,
    Map<String, dynamic>? configuration,
  }) : configuration = configuration ?? {};
  factory UtilityState.fromJson(Map<String, dynamic> json) => UtilityState(
    id: json['id'] as String,
    kind: json['kind'] as String,
    name: json['name'] as String,
    description: json['kind'] == speedKind
        ? speedDescriptionFor(json['description'] as String? ?? '')
        : json['description'] as String? ?? '',
    // Preserve the current game count; only the fresh/reset default changed.
    value: json['value'] as int? ?? 0,
    defaultValue: json['kind'] == speedKind
        ? speedStart
        : json['defaultValue'] as int? ?? 0,
    isActive: json['isActive'] as bool? ?? false,
    visible: json['visible'] as bool? ?? true,
    colors: json['colors'] as String? ?? '',
    artworkUrl: json['artworkUrl'] as String?,
    configuration: jsonMap(json['configuration'] ?? {}),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind,
    'name': name,
    'description': description,
    'value': value,
    'defaultValue': defaultValue,
    'isActive': isActive,
    'visible': visible,
    'colors': colors,
    'artworkUrl': artworkUrl,
    'configuration': configuration,
  };

  /// Imported phone utilities retain their one-shot hold gesture instead of
  /// adopting the Table's accelerating hold. New Table utilities are unchanged.
  bool get legacySingleStepHold =>
      configuration['legacyInteractionVersion'] == 1;
  int get legacyHoldIncrement =>
      configuration['longPressIncrement'] as int? ?? 5;

  /// Retire only the exact prior stock artwork, never arbitrary user art.
  String? resolveArtworkUrl(String? url) {
    if (kind == ringKind && url == _oldRingArtworkUrl) return ringArtworkUrl;
    if (kind == 'storm_count' &&
        !legacySingleStepHold &&
        url == _oldStormArtworkUrl) {
      return stormArtworkUrl;
    }
    return url;
  }

  String? get displayedArtworkUrl {
    final selected = legacySingleStepHold && configuration['type'] == 'toggle'
        ? configuration[isActive ? 'onArtworkUrl' : 'offArtworkUrl']
                  as String? ??
              artworkUrl
        : artworkUrl;
    if (selected != null) return resolveArtworkUrl(selected);

    // Prior default-on-board tools stored null and no choices. Before this
    // flag existed a user could only remove a saved selection, which left
    // its choices behind. In either removal case preserve the blank display.
    final options = configuration['artworkOptions'];
    if (hasStockArtworkFallback &&
        !legacySingleStepHold &&
        configuration['artworkCleared'] != true &&
        !(options is List && options.isNotEmpty)) {
      return catalogArtworkUrlFor(kind);
    }
    return null;
  }

  int valueAfterDelta(int n, int delta) => kind == speedKind
      ? (n + delta).clamp(speedStart, speedMax)
      : kind == 'life_total'
      ? n + delta
      : (n + delta < 0 ? 0 : n + delta);

  // Refresh only stock copy. Imported user-authored notes remain verbatim.
  static String actionInstructions(String kind, String original) => switch ((
    kind,
    original,
  )) {
    ('krenko_mob_boss', 'Nontoken goblins you control') =>
      'Set the number of nontoken Goblins you control.',
    ('krenko_tin_street', "Krenko's power") => 'Set Krenko’s power.',
    ('hare_apparent', 'Hare Apparents you control') =>
      'Set the number of Hare Apparents you control, including this one.',
    (
      'the_unbeatable_squirrel_girl',
      'Nontoken Squirrels you control (including Squirrel Girl)',
    ) =>
      'Set the number of nontoken Squirrels you control, including Squirrel Girl.',
    ('cathars_crusade', 'Creature ETB triggers') =>
      'Set the number of pending creature-entry triggers.',
    _ => original,
  };
  String get displayedDescription =>
      legacySingleStepHold && configuration['type'] == 'toggle' && !isActive
      ? configuration['offDescription'] as String? ?? ''
      : actionInstructions(kind, description);
  UtilityState copy() => UtilityState.fromJson(cloneJson(toJson()));
}

List<UtilityState> defaultUtilities() => [
  UtilityState(
    id: newEntityId(),
    kind: 'storm_count',
    name: 'Storm',
    artworkUrl: UtilityState.stormArtworkUrl,
  ),
  UtilityState(
    id: newEntityId(),
    kind: 'mana_pool',
    name: 'Mana pool',
    artworkUrl: UtilityState.manaPoolArtworkUrl,
  ),
];

class ModifierSource {
  String id;
  String ownerPlayerId;
  String definitionId;
  String name;
  bool global;
  bool enabled;
  int count;
  int revision;
  Map<String, dynamic> configuration;
  ModifierSource({
    required this.id,
    required this.ownerPlayerId,
    this.definitionId = '',
    this.name = '',
    this.global = false,
    this.enabled = false,
    this.count = 0,
    this.revision = 0,
    Map<String, dynamic>? configuration,
  }) : configuration = configuration ?? {};
  factory ModifierSource.fromJson(Map<String, dynamic> json) => ModifierSource(
    id: json['id'] as String,
    ownerPlayerId: json['ownerPlayerId'] as String,
    definitionId: json['definitionId'] as String? ?? '',
    name: json['name'] as String? ?? '',
    global: json['global'] as bool? ?? false,
    enabled: json['enabled'] as bool? ?? false,
    count: json['count'] as int? ?? 0,
    revision: json['revision'] as int? ?? 0,
    configuration: jsonMap(json['configuration'] ?? {}),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'ownerPlayerId': ownerPlayerId,
    'definitionId': definitionId,
    'name': name,
    'global': global,
    'enabled': enabled,
    'count': count,
    'revision': revision,
    'configuration': configuration,
  };
  ModifierSource copy() => ModifierSource.fromJson(cloneJson(toJson()));
}

class CommanderSource {
  String id;
  String ownerPlayerId;
  String name;
  bool active;
  int tax;
  CommanderSource({
    required this.id,
    required this.ownerPlayerId,
    required this.name,
    this.active = true,
    this.tax = 0,
  });
  factory CommanderSource.fromJson(Map<String, dynamic> json) =>
      CommanderSource(
        id: json['id'] as String,
        ownerPlayerId: json['ownerPlayerId'] as String,
        name: json['name'] as String,
        active: json['active'] as bool? ?? true,
        tax: json['tax'] as int? ?? 0,
      );
  Map<String, dynamic> toJson() => {
    'id': id,
    'ownerPlayerId': ownerPlayerId,
    'name': name,
    'active': active,
    if (tax != 0) 'tax': tax,
  };
  CommanderSource copy() => CommanderSource.fromJson(toJson());
}

/// Field-level inverse, including whether a map key existed before the command.
class HistoryChange {
  List<dynamic> path;
  dynamic before;
  dynamic after;
  bool beforeExists;
  bool afterExists;
  HistoryChange({
    required this.path,
    this.before,
    this.after,
    this.beforeExists = true,
    this.afterExists = true,
  });
  HistoryChange copy() => HistoryChange(
    path: List.of(path),
    before: cloneJsonValue(before),
    after: cloneJsonValue(after),
    beforeExists: beforeExists,
    afterExists: afterExists,
  );
  factory HistoryChange.fromJson(Map<String, dynamic> json) => HistoryChange(
    path: List<dynamic>.from(json['path'] as List),
    before: json['before'],
    after: json['after'],
    beforeExists: json['beforeExists'] as bool,
    afterExists: json['afterExists'] as bool,
  );
  Map<String, dynamic> toJson() => {
    'path': path,
    'before': before,
    'after': after,
    'beforeExists': beforeExists,
    'afterExists': afterExists,
  };
}

class HistoryCommand {
  String id;
  String label;
  DateTime at;
  int revision;
  int? delta;
  List<HistoryChange> changes;
  List<TokenQuantityChange> tokenChanges;
  HistoryCommand({
    required this.id,
    required this.label,
    required this.at,
    required this.revision,
    this.delta,
    required this.changes,
    List<TokenQuantityChange>? tokenChanges,
  }) : tokenChanges = tokenChanges ?? [];
  HistoryCommand copy() => HistoryCommand(
    id: id,
    label: label,
    at: at,
    revision: revision,
    delta: delta,
    changes: changes.map((change) => change.copy()).toList(),
    // TokenQuantityChange contains only immutable primitive fields.
    tokenChanges: List.of(tokenChanges),
  );
  factory HistoryCommand.fromJson(Map<String, dynamic> json) => HistoryCommand(
    id: json['id'] as String,
    label: json['label'] as String,
    at: DateTime.parse(json['at'] as String),
    revision: json['revision'] as int,
    delta: json['delta'] as int?,
    changes: _objects(json['changes'], HistoryChange.fromJson),
    tokenChanges: _objects(json['tokenChanges'], TokenQuantityChange.fromJson),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'at': at.toIso8601String(),
    'revision': revision,
    'delta': delta,
    'changes': changes.map((value) => value.toJson()).toList(),
    'tokenChanges': tokenChanges.map((value) => value.toJson()).toList(),
  };
}

/// Effective results, distinct from the requested amount and from inferred deaths.
class TokenQuantityChange {
  final String playerId;
  final String entityId;
  final String definitionId;
  final String name;
  final int delta;
  const TokenQuantityChange({
    required this.playerId,
    required this.entityId,
    required this.definitionId,
    required this.name,
    required this.delta,
  });
  factory TokenQuantityChange.fromJson(Map<String, dynamic> json) =>
      TokenQuantityChange(
        playerId: json['playerId'] as String,
        entityId: json['entityId'] as String,
        definitionId: json['definitionId'] as String,
        name: json['name'] as String,
        delta: json['delta'] as int,
      );
  Map<String, dynamic> toJson() => {
    'playerId': playerId,
    'entityId': entityId,
    'definitionId': definitionId,
    'name': name,
    'delta': delta,
  };
}

class HistoryEntry {
  String id;
  String label;
  String? playerId;
  String? playerLabel;
  String? groupKey;
  DateTime createdAt;
  DateTime updatedAt;
  List<String> affectedPlayerIds;
  List<HistoryCommand> commands;
  bool undone;
  String? undoNote;
  HistoryEntry({
    required this.id,
    required this.label,
    this.playerId,
    this.playerLabel,
    this.groupKey,
    required this.createdAt,
    required this.updatedAt,
    required this.affectedPlayerIds,
    required this.commands,
    this.undone = false,
    this.undoNote,
  });
  int get totalDelta =>
      commands.fold(0, (total, command) => total + (command.delta ?? 0));
  String get tokenSummary {
    final totals = <String, int>{};
    final labels = <String, String>{};
    for (final command in commands) {
      for (final change in command.tokenChanges) {
        final key =
            '${change.playerId}:${change.entityId}:${change.delta.sign}';
        totals[key] = (totals[key] ?? 0) + change.delta;
        labels[key] = change.name;
      }
    }
    return totals.entries
        .map(
          (entry) =>
              '${labels[entry.key]} ${entry.value >= 0 ? '+' : ''}${entry.value}',
        )
        .join(' · ');
  }

  String get summary {
    if ((groupKey?.startsWith('token-add:') == true ||
            groupKey?.startsWith('token-remove:') == true) &&
        tokenSummary.isNotEmpty) {
      return tokenSummary;
    }
    if (groupKey?.startsWith('life:') == true) {
      final value = totalDelta;
      return 'Life ${value >= 0 ? '+' : ''}$value';
    }
    if (commands.length > 1 &&
        commands.every((command) => command.delta != null)) {
      return '$label (${totalDelta >= 0 ? '+' : ''}$totalDelta total)';
    }
    if (commands.length > 1) return '$label ×${commands.length}';
    return label;
  }

  HistoryEntry copy() => HistoryEntry(
    id: id,
    label: label,
    playerId: playerId,
    playerLabel: playerLabel,
    groupKey: groupKey,
    createdAt: createdAt,
    updatedAt: updatedAt,
    affectedPlayerIds: List.of(affectedPlayerIds),
    commands: commands.map((command) => command.copy()).toList(),
    undone: undone,
    undoNote: undoNote,
  );
  factory HistoryEntry.fromJson(Map<String, dynamic> json) => HistoryEntry(
    id: json['id'] as String,
    label: json['label'] as String,
    playerId: json['playerId'] as String?,
    playerLabel: json['playerLabel'] as String?,
    groupKey: json['groupKey'] as String?,
    createdAt: DateTime.parse(json['createdAt'] as String),
    updatedAt: DateTime.parse(json['updatedAt'] as String),
    affectedPlayerIds: (json['affectedPlayerIds'] as List).cast<String>(),
    commands: _objects(json['commands'], HistoryCommand.fromJson),
    undone: json['undone'] as bool? ?? false,
    undoNote: json['undoNote'] as String?,
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'playerId': playerId,
    'playerLabel': playerLabel,
    'groupKey': groupKey,
    'createdAt': createdAt.toIso8601String(),
    'updatedAt': updatedAt.toIso8601String(),
    'affectedPlayerIds': affectedPlayerIds,
    'commands': commands.map((value) => value.toJson()).toList(),
    'undone': undone,
    'undoNote': undoNote,
  };
}

class GameArchive {
  String id;
  String label;
  DateTime savedAt;
  GameSession session;
  Map<String, String> playerLabels;
  GameArchive({
    required this.id,
    required this.label,
    required this.savedAt,
    required this.session,
    Map<String, String>? playerLabels,
  }) : playerLabels = playerLabels ?? {};
  factory GameArchive.fromJson(Map<String, dynamic> json) => GameArchive(
    id: json['id'] as String,
    label: json['label'] as String,
    savedAt: DateTime.parse(json['savedAt'] as String),
    session: GameSession.fromJson(jsonMap(json['session'])),
    playerLabels: _strings(json['playerLabels']),
  );
  Map<String, dynamic> toJson() => {
    'id': id,
    'label': label,
    'savedAt': savedAt.toIso8601String(),
    'session': session.toJson(),
    'playerLabels': playerLabels,
  };
  GameArchive copy() => GameArchive(
    id: id,
    label: label,
    savedAt: savedAt,
    session: session.copy(),
    playerLabels: Map.of(playerLabels),
  );
}
