import 'baccarat_detail_models.dart';

enum LonghuZoneTone { dragon, tiger, tie }

class LonghuSpotSpec {
  const LonghuSpotSpec({
    required this.id,
    required this.label,
    required this.aliases,
    required this.tone,
    this.isSide = false,
  });

  final String id;
  final String label;
  final List<String> aliases;
  final LonghuZoneTone tone;
  final bool isSide;
}

const longhuTopRowSpecs = <LonghuSpotSpec>[
  LonghuSpotSpec(
    id: 'dragonOdd',
    label: '龙单',
    aliases: ['dragonSingle', 'dragonOdd', 'dragon_odd', 'dragon_single'],
    tone: LonghuZoneTone.dragon,
    isSide: true,
  ),
  LonghuSpotSpec(
    id: 'dragonEven',
    label: '龙双',
    aliases: ['dragonDouble', 'dragonEven', 'dragon_even', 'dragon_double'],
    tone: LonghuZoneTone.dragon,
    isSide: true,
  ),
  LonghuSpotSpec(
    id: 'dragonRed',
    label: '龙红',
    aliases: ['dragonRed', 'dragon_red'],
    tone: LonghuZoneTone.dragon,
    isSide: true,
  ),
  LonghuSpotSpec(
    id: 'dragonBlack',
    label: '龙黑',
    aliases: ['dragonBlack', 'dragon_black'],
    tone: LonghuZoneTone.dragon,
    isSide: true,
  ),
  LonghuSpotSpec(
    id: 'tigerBlack',
    label: '虎黑',
    aliases: ['tigerBlack', 'tiger_black'],
    tone: LonghuZoneTone.tiger,
    isSide: true,
  ),
  LonghuSpotSpec(
    id: 'tigerRed',
    label: '虎红',
    aliases: ['tigerRed', 'tiger_red'],
    tone: LonghuZoneTone.tiger,
    isSide: true,
  ),
  LonghuSpotSpec(
    id: 'tigerEven',
    label: '虎双',
    aliases: ['tigerDouble', 'tigerEven', 'tiger_even', 'tiger_double'],
    tone: LonghuZoneTone.tiger,
    isSide: true,
  ),
  LonghuSpotSpec(
    id: 'tigerOdd',
    label: '虎单',
    aliases: ['tigerSingle', 'tigerOdd', 'tiger_odd', 'tiger_single'],
    tone: LonghuZoneTone.tiger,
    isSide: true,
  ),
];

const longhuBottomRowSpecs = <LonghuSpotSpec>[
  LonghuSpotSpec(
    id: 'dragon',
    label: '龙',
    aliases: ['dragon'],
    tone: LonghuZoneTone.dragon,
  ),
  LonghuSpotSpec(
    id: 'tie',
    label: '和',
    aliases: ['tie'],
    tone: LonghuZoneTone.tie,
  ),
  LonghuSpotSpec(
    id: 'tiger',
    label: '虎',
    aliases: ['tiger'],
    tone: LonghuZoneTone.tiger,
  ),
];

const _sideAliasGroups = <List<String>>[
  ['dragonRed', 'dragon_red', '龙红', '龍紅', 'Dragon Red'],
  ['dragonBlack', 'dragon_black', '龙黑', '龍黑', 'Dragon Black'],
  [
    'dragonDouble',
    'dragonEven',
    'dragon_even',
    'dragon_double',
    '龙双',
    '龍雙',
    'Dragon Even',
  ],
  [
    'dragonSingle',
    'dragonOdd',
    'dragon_odd',
    'dragon_single',
    '龙单',
    '龍單',
    'Dragon Odd',
  ],
  ['tigerRed', 'tiger_red', '虎红', '虎紅', 'Tiger Red'],
  ['tigerBlack', 'tiger_black', '虎黑', 'Tiger Black'],
  [
    'tigerDouble',
    'tigerEven',
    'tiger_even',
    'tiger_double',
    '虎双',
    '虎雙',
    'Tiger Even',
  ],
  [
    'tigerSingle',
    'tigerOdd',
    'tiger_odd',
    'tiger_single',
    '虎单',
    '虎單',
    'Tiger Odd',
  ],
];

const _restrictedAfterRound30Keys = <String>{
  'dragonsingle',
  'dragondouble',
  'dragoneven',
  'dragonodd',
  'tigersingle',
  'tigerdouble',
  'tigereven',
  'tigerodd',
  '龙单',
  '龍單',
  '龙双',
  '龍雙',
  '虎单',
  '虎單',
  '虎双',
  '虎雙',
};

const _directLimitKeys = <String>{
  'dragonred',
  'dragonblack',
  'dragonsingle',
  'dragondouble',
  'dragoneven',
  'dragonodd',
  'tigerred',
  'tigerblack',
  'tigersingle',
  'tigerdouble',
  'tigereven',
  'tigerodd',
};

String compactLonghuKey(String value) =>
    value.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]'), '');

/// Resolves a [BaccaratResultOption] for [spec] using backend key aliases and
/// label fallbacks. Returns null when the backend did not provide the option.
BaccaratResultOption? resolveLonghuOption(
  List<BaccaratResultOption> options,
  LonghuSpotSpec spec,
) {
  final wanted = {
    ...spec.aliases.map(compactLonghuKey),
    compactLonghuKey(spec.label),
  };
  for (final option in options) {
    if (wanted.contains(compactLonghuKey(option.key))) return option;
  }
  for (final option in options) {
    if (wanted.contains(compactLonghuKey(option.name))) return option;
  }
  return null;
}

/// Mirrors member-site `isBetRestricted`: odd/even Longhu side bets are
/// disabled after round 30 (`roundNo > 30`).
bool isLonghuBetRestricted(int? roundNo, String? betKey) {
  if (roundNo == null || roundNo <= 30 || betKey == null || betKey.isEmpty) {
    return false;
  }
  return _restrictedAfterRound30Keys.contains(compactLonghuKey(betKey));
}

/// Mirrors member-site `longhuKeyWins` with normalized alias matching.
bool longhuKeyWins(String betKey, Set<String> winners) {
  final compactBet = compactLonghuKey(betKey);
  if (compactBet.isEmpty) return false;
  final compactWinners = winners.map(compactLonghuKey).toSet();
  for (final group in _sideAliasGroups) {
    final compactGroup = group.map(compactLonghuKey).toSet();
    if (compactGroup.contains(compactBet)) {
      return compactGroup.any(compactWinners.contains);
    }
  }
  return compactWinners.contains(compactBet);
}

bool isLonghuDirectLimitKey(String betKey) =>
    _directLimitKeys.contains(compactLonghuKey(betKey));
