import 'dart:math';

/// 56 bold, concrete, visually distinct everyday symbols (plants, animals, tools,
/// vehicles, nature, buildings, everyday objects). Kept identical between Desktop and Mobile
/// so workers who cannot read or write can recognize their voice notes at a glance.
const List<String> voiceNoteIcons = [
  '🌻', '🌴', '🍎', '🍋', '🍉', '🍇', '🌽', '🌾',
  '🐓', '🐄', '🐑', '🐪', '🐴', '🐝', '🐟', '🦅',
  '🚜', '🚛', '🚗', '🚲', '⛵', '✈️', '🏠', '⛺',
  '🕌', '🏭', '🔨', '🔧', '🪓', '🪜', '🪣', '🔑',
  '💡', '🔦', '🧭', '⏰', '☎️', '📻', '🥁', '🎒',
  '🧰', '🧲', '🔋', '☀️', '🌙', '⭐', '🌧️', '🔥',
  '💧', '🏔️', '⚽', '🎁', '🎈', '👑', '💎', '🪴',
];

final _voiceRng = Random();

/// Pick a random distinctive icon, avoiding recently used icons when possible.
String pickRandomVoiceIcon({Iterable<String> avoid = const [], Random? rng}) {
  final avoidSet = avoid.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet();
  final candidates = voiceNoteIcons.where((ic) => !avoidSet.contains(ic)).toList();
  final pool = candidates.isNotEmpty ? candidates : voiceNoteIcons;
  return pool[(rng ?? _voiceRng).nextInt(pool.length)];
}

/// Deterministic fallback icon for legacy voice clips with no stored icon.
String fallbackVoiceIcon(Object? seed) {
  final s = (seed ?? 0).toString();
  var h = 2166136261;
  for (final code in s.codeUnits) {
    h ^= code;
    h = (h * 16777619) & 0x7fffffff;
  }
  return voiceNoteIcons[h % voiceNoteIcons.length];
}
