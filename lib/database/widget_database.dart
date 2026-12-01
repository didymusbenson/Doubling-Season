import 'package:flutter/foundation.dart';
import '../models/widget_definition.dart';
import '../utils/artwork_metadata_enricher.dart';
import '../models/token_definition.dart'; // For ArtworkVariant

class WidgetDatabase extends ChangeNotifier {
  List<WidgetDefinition> _widgets = [];
  List<WidgetDefinition> _filteredWidgets = [];
  String _searchQuery = '';
  WidgetType? _selectedType;

  bool _isLoaded = false;

  bool get isLoaded => _isLoaded;
  List<WidgetDefinition> get filteredWidgets => _filteredWidgets;

  String get searchQuery => _searchQuery;
  set searchQuery(String value) {
    _searchQuery = value;
    _applyFilters();
    notifyListeners();
  }

  WidgetType? get selectedType => _selectedType;
  set selectedType(WidgetType? value) {
    _selectedType = value;
    _applyFilters();
    notifyListeners();
  }

  WidgetDatabase() {
    loadWidgets();
  }

  Iterable<ArtworkVariant> get allArtwork =>
      _widgets.expand((definition) => definition.artwork);

  /// Instance widgetId is a UUID, not a definition ID. Prefer a unique action
  /// or known image identity; editable names are only a legacy fallback.
  List<ArtworkVariant> artworkFor({
    required String name,
    required List<ArtworkVariant> existing,
    String? selectedUrl,
    String? actionType,
    bool isCustom = false,
  }) {
    if (isCustom) return const [];
    if (actionType != null && actionType.isNotEmpty) {
      final matches =
          _widgets.where((d) => d.actionType == actionType).toList();
      if (matches.length == 1) return matches.single.artwork;
    }
    final identities = {
      for (final variant in existing)
        ArtworkMetadataEnricher.identity(variant.url),
      if (selectedUrl != null) ArtworkMetadataEnricher.identity(selectedUrl),
    };
    final matches = _widgets
        .where(
          (d) => d.artwork.any(
            (v) => identities.contains(ArtworkMetadataEnricher.identity(v.url)),
          ),
        )
        .toList();
    if (matches.length == 1) return matches.single.artwork;
    if (matches.length > 1) return const []; // Do not guess across definitions.
    final named = _widgets.where((d) => d.name == name).toList();
    return named.length == 1 ? named.single.artwork : const [];
  }

  /// Load predefined widget definitions
  void loadWidgets() {
    _widgets = [
      // Tracker Widgets
      WidgetDefinition(
        id: 'life_total',
        type: WidgetType.tracker,
        name: 'Life Total',
        description:
            '', // No description needed - players know what life totals are
        colorIdentity: '', // Colorless
        defaultValue: 40,
        tapIncrement: 1,
        longPressIncrement: 5,
        artwork: [
          ArtworkVariant(
              set: 'KLD',
              artist: 'Cliff Childs',
              url:
                  'https://cards.scryfall.io/display/front/8/5/8542d37d-99cd-4b64-a524-94d2b2a4d9c3.webp?1573516060'),
        ],
      ),
      WidgetDefinition(
        id: 'poison_counters',
        type: WidgetType.tracker,
        name: 'Poison Counters',
        description:
            '', // No description needed - players know what poison counters are
        colorIdentity: 'BG', // Black/Green
        defaultValue: 0,
        tapIncrement: 1,
        longPressIncrement: 5,
        artwork: [
          ArtworkVariant(
              set: 'ONE',
              artist: 'Artist unknown',
              url:
                  'https://cards.scryfall.io/display/front/4/0/40255bfa-0004-45f1-a31b-17d385f09a95.webp?1675957570'),
        ],
      ),
      WidgetDefinition(
        id: 'radiation_counters',
        type: WidgetType.tracker,
        name: 'Radiation Counters',
        description: '',
        colorIdentity: 'UGB', // Blue/Green/Black
        defaultValue: 0,
        tapIncrement: 1,
        longPressIncrement: 5,
        artwork: [
          ArtworkVariant(
              set: 'PIP',
              artist: 'Skinnyelbows',
              url:
                  'https://cards.scryfall.io/display/front/0/8/0886657d-afb0-4f1f-9af7-960724793077.webp?1707358335'),
        ],
      ),
      WidgetDefinition(
        id: 'energy_counters',
        type: WidgetType.tracker,
        name: 'Energy Counters',
        description: '',
        colorIdentity: 'GUR', // Green/Blue/Red
        defaultValue: 0,
        tapIncrement: 1,
        longPressIncrement: 5,
        artwork: [
          ArtworkVariant(
              set: 'PIP',
              artist: 'Rafater',
              url:
                  'https://cards.scryfall.io/display/front/2/a/2a794202-875f-4397-a8de-9722c8d78448.webp?1708711465'),
          ArtworkVariant(
              set: 'NA',
              artist: 'Liz Leo',
              url:
                  'https://cards.scryfall.io/display/front/a/4/a446b9f8-cb22-408a-93ff-bee44a0dccc0.webp?1717192462'),
        ],
      ),
      WidgetDefinition(
        id: 'experience_counters',
        type: WidgetType.tracker,
        name: 'Experience Counters',
        description: '',
        colorIdentity: 'WUBRG', // All colors
        defaultValue: 0,
        tapIncrement: 1,
        longPressIncrement: 5,
        artwork: [
          ArtworkVariant(
              set: 'CM2',
              artist: 'Artist unknown',
              url:
                  'https://cards.scryfall.io/display/front/1/3/1374bfa2-9714-486d-90aa-7a9b8d8ef3a8.webp?1562871544'),
        ],
      ),
      WidgetDefinition(
        id: 'storm_count',
        type: WidgetType.tracker,
        name: 'Storm Count',
        description: '',
        colorIdentity: 'UR', // Blue/Red
        defaultValue: 0,
        tapIncrement: 1,
        longPressIncrement: 5,
        artwork: [
          ArtworkVariant(
              set: '2X2',
              artist: 'Donato Giancola',
              url:
                  'https://cards.scryfall.io/display/front/e/c/ec17fa3c-9033-4eab-a236-3f0068595536.webp?1674097527'),
        ],
      ),
      WidgetDefinition(
        id: 'commander_tax',
        type: WidgetType.tracker,
        name: 'Commander Tax',
        description: '',
        colorIdentity: 'WUBRG', // All colors
        defaultValue: 0,
        tapIncrement: 1,
        longPressIncrement: 5,
        artwork: [
          ArtworkVariant(
              set: 'CMM',
              artist: 'Mike Bierek',
              url:
                  'https://cards.scryfall.io/display/front/4/6/46ca0b66-a000-4483-b916-f5b89e710244.webp?1689999818'),
        ],
      ),

      // Toggle Widgets
      WidgetDefinition(
        id: 'monarch',
        type: WidgetType.toggle,
        name: 'The Monarch',
        description: 'You are the Monarch. Draw an extra card at end of turn.',
        offDescription: 'You are not the Monarch.',
        colorIdentity: 'WBR', // White/Black/Red
        artwork: [
          ArtworkVariant(
              set: 'CN2',
              artist: 'Mike Bierek',
              url:
                  'https://cards.scryfall.io/display/front/4/0/40b79918-22a7-4fff-82a6-8ebfe6e87185.webp?1680498245'),
          ArtworkVariant(
              set: 'FIC',
              artist: 'Nereida',
              url:
                  'https://cards.scryfall.io/display/front/6/6/66f569e1-5a37-4801-be01-9c5d44a82427.webp?1749245701'),
          ArtworkVariant(
              set: 'OTC',
              artist: 'Volkan Baǵa',
              url:
                  'https://cards.scryfall.io/display/front/9/7/97793b27-54d1-4870-9a86-680741ca8730.webp?1712320267'),
          ArtworkVariant(
              set: 'LTC',
              artist: 'Audrey Benjaminsen',
              url:
                  'https://cards.scryfall.io/display/front/6/3/63455c28-3e53-45b1-8d0b-a5045dab1fb9.webp?1686264959'),
        ],
      ),
      WidgetDefinition(
        id: 'day_night',
        type: WidgetType.toggle,
        name: 'Day/Night',
        description: 'It is Day.',
        offDescription: 'It is Night.',
        colorIdentity: 'WG', // White/Green
        artwork: [
          ArtworkVariant(
              set: 'VOW',
              artist: 'Johan Grenier',
              url:
                  'https://cards.scryfall.io/display/front/d/c/dc26e13b-7a0f-4e7f-8593-4f22234f4517.webp?1675457589'),
        ],
      ),
      WidgetDefinition(
        id: 'citys_blessing',
        type: WidgetType.toggle,
        name: "City's Blessing",
        description: "You have the City's Blessing.",
        offDescription: "You do not have the City's Blessing.",
        colorIdentity: 'W', // White
        artwork: [
          ArtworkVariant(
              set: 'RIX',
              artist: 'Yeong-Hao Han',
              url:
                  'https://cards.scryfall.io/display/front/b/a/ba64ed3e-93c5-406f-a38d-65cc68472122.webp?1691108010'),
        ],
      ),
      WidgetDefinition(
        id: 'initiative',
        type: WidgetType.toggle,
        name: 'The Initiative',
        description: 'You have the Initiative.',
        offDescription: 'You do not have the Initiative.',
        colorIdentity: '', // Colorless
        artwork: [
          ArtworkVariant(
              set: 'CLB',
              artist: 'Ioannis Fiore',
              url:
                  'https://cards.scryfall.io/display/back/2/c/2c65185b-6cf0-451d-985e-56aa45d9a57d.webp?1707897435'),
        ],
      ),

      // Special Utilities (Action Trackers)
      WidgetDefinition(
        id: 'krenko_mob_boss',
        type: WidgetType.special,
        name: 'Krenko, Mob Boss',
        description: 'Nontoken goblins you control',
        colorIdentity: 'R', // Red
        defaultValue: 1, // Start with Krenko himself
        hasAction: true,
        actionButtonText: 'Make Goblins',
        actionType: 'krenko_mob_boss',
        artwork: [
          ArtworkVariant(
              set: 'FDN',
              artist: 'Lie Setiawan',
              url:
                  'https://cards.scryfall.io/display/front/8/2/824b2d73-2151-4e5e-9f05-8f63e2bdcaa9.webp?1730632010'),
          ArtworkVariant(
              set: 'RVR',
              artist: 'Ai Nanahira',
              url:
                  'https://cards.scryfall.io/display/front/8/0/8056ff64-1bd3-46ae-a0aa-c22305c2b654.webp?1702429876'),
          ArtworkVariant(
              set: 'DDN',
              artist: 'Karl Kopinski',
              url:
                  'https://cards.scryfall.io/display/front/5/a/5a04a833-0ccf-4f59-9d94-2018e2f220e0.webp?1592754664'),
        ],
      ),
      WidgetDefinition(
        id: 'krenko_tin_street',
        type: WidgetType.special,
        name: 'Krenko, Tin Street Kingpin',
        description: "Krenko's power",
        colorIdentity: 'R', // Red
        defaultValue: 1, // Krenko starts as a 1/1
        hasAction: true,
        actionButtonText: 'Make Goblins',
        actionType: 'krenko_tin_street',
        artwork: [
          ArtworkVariant(
              set: 'J25',
              artist: 'Viko Menezes',
              url:
                  'https://cards.scryfall.io/display/front/0/c/0c7d8714-a0ef-4ae8-909b-60f3319c646c.webp?1730487786'),
          ArtworkVariant(
              set: 'SLD',
              artist: 'Paolo Parente',
              url:
                  'https://cards.scryfall.io/display/front/a/7/a762a954-1166-4c6c-bf87-0f68a5a24f3e.webp?1759413223'),
          ArtworkVariant(
              set: 'WAR',
              artist: 'Mark Behm',
              url:
                  'https://cards.scryfall.io/display/front/3/7/37ed04d3-cfa1-4778-aea6-b4c2c29e6e0a.webp?1559959382'),
        ],
      ),
      WidgetDefinition(
        id: 'cathars_crusade',
        type: WidgetType.special,
        name: "Cathar's Crusade",
        description: 'Creature ETB triggers',
        colorIdentity: 'W', // White enchantment
        defaultValue: 0, // Starts at 0 (no creatures entered yet)
        hasAction: true,
        actionButtonText: 'Resolve All',
        actionType: 'cathars_crusade',
        artwork: [
          ArtworkVariant(
              set: 'INR',
              artist: 'Karl Kopinski',
              url:
                  'https://cards.scryfall.io/display/front/5/2/5296e353-2efc-4d72-a877-7957eff630b9.webp?1736467489'),
          ArtworkVariant(
              set: 'SLD',
              artist: 'Stephen Andrade',
              url:
                  'https://cards.scryfall.io/display/front/3/e/3ebdc35c-019d-41d9-aff7-b317246aefb1.webp?1744789847'),
        ],
      ),
      WidgetDefinition(
        id: 'academy_manufactor',
        type: WidgetType.special,
        name: 'Academy Manufactor',
        description: 'Clue/Food/Treasure replacement',
        colorIdentity: '', // Colorless
        defaultValue: 1, // Start with 1 copy
        hasAction: true,
        actionButtonText: 'Make Tokens',
        actionType: 'academy_manufactor',
        artwork: [
          ArtworkVariant(
              set: 'SLD',
              artist: 'Ben Millar',
              url:
                  'https://cards.scryfall.io/display/front/5/f/5f0d37b6-c092-439b-ba8e-e297ad35f155.webp?1758777214'),
          ArtworkVariant(
              set: 'MH2',
              artist: 'Campbell White',
              url:
                  'https://cards.scryfall.io/display/front/b/6/b67c27f1-12d1-4c48-9e22-31c43a9ecbbc.webp?1681082373'),
        ],
      ),
      WidgetDefinition(
        id: 'rhys_the_redeemed',
        type: WidgetType.special,
        name: 'Rhys the Redeemed',
        description: 'Copy each creature token you control',
        colorIdentity: 'GW', // Green/White hybrid
        defaultValue: 0, // Action-only — no tracker value
        hasAction: true,
        actionButtonText: 'Copy Tokens',
        actionType: 'rhys_the_redeemed',
        actionOnly: true, // No counter, no +/- buttons — just the action button
        artwork: [
          ArtworkVariant(
              set: '2XM',
              artist: 'Steve Prescott',
              url:
                  'https://cards.scryfall.io/display/front/b/9/b91dadcb-31e9-43b0-b425-c9311af3e9d7.webp?1783930128'),
          ArtworkVariant(
              set: 'TLE',
              artist: 'Viacom',
              url:
                  'https://cards.scryfall.io/display/front/e/b/ebcf9ad6-5c1c-4b12-9778-2b9338bf49aa.webp?1783904844'),
        ],
      ),
      WidgetDefinition(
        id: 'hare_apparent',
        type: WidgetType.special,
        name: 'Hare Apparent',
        description: 'Hare Apparents you control',
        colorIdentity: 'W', // White
        defaultValue: 1, // Start with one Hare Apparent
        hasAction: true,
        actionButtonText: 'Make Rabbits',
        actionType: 'hare_apparent',
        artwork: [
          ArtworkVariant(
              set: 'FDN',
              artist: 'Milivoj Ćeran',
              url:
                  'https://cards.scryfall.io/display/front/9/f/9fc6f0e9-eb5f-4bc0-b3d7-756644b66d12.webp?1730488646'),
        ],
      ),
      WidgetDefinition(
        id: 'brudiclad_telchor_engineer',
        type: WidgetType.special,
        name: 'Brudiclad, Telchor Engineer',
        description: 'Make a Myr, then copy a token across the board',
        colorIdentity: 'UR',
        defaultValue: 0,
        hasAction: true,
        actionButtonText: 'Resolve Trigger',
        actionType: 'brudiclad_telchor_engineer',
        actionOnly: true,
        artwork: [
          ArtworkVariant(
              set: '2XM',
              artist: 'Daarken',
              url:
                  'https://cards.scryfall.io/display/front/2/5/25eff27a-eb58-4a95-b2df-4a341cf9bef6.webp?1783930137'),
          ArtworkVariant(
              set: 'C18',
              artist: 'Daarken',
              url:
                  'https://cards.scryfall.io/display/front/c/8/c8f6fd4d-7761-482c-a641-97eab1553e6a.webp?1783934329'),
        ],
      ),
    ];

    _isLoaded = true;
    _applyFilters();
    notifyListeners();
  }

  void _applyFilters() {
    var filtered = _widgets;

    // Apply type filter
    if (_selectedType != null) {
      filtered = filtered.where((w) => w.type == _selectedType).toList();
    }

    // Apply search query
    if (_searchQuery.isNotEmpty) {
      filtered =
          filtered.where((w) => w.matches(searchQuery: _searchQuery)).toList();
    }

    // Sort by type: Special first, then Tracker, then Toggle
    filtered.sort((a, b) {
      final aPriority = _getTypeSortPriority(a.type);
      final bPriority = _getTypeSortPriority(b.type);
      return aPriority.compareTo(bPriority);
    });

    _filteredWidgets = filtered;
  }

  /// Returns sort priority for widget types (lower = higher priority)
  int _getTypeSortPriority(WidgetType type) {
    switch (type) {
      case WidgetType.special:
        return 0; // Highest priority
      case WidgetType.tracker:
        return 1;
      case WidgetType.toggle:
        return 2;
    }
  }

  void clearFilters() {
    _searchQuery = '';
    _selectedType = null;
    _applyFilters();
    notifyListeners();
  }
}
