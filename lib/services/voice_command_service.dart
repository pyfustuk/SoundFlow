import 'recommendation_service.dart';

enum VoiceIntentAction {
  search,
  playFirst,
  queueFirst,
  pause,
  resume,
  next,
  previous,
}

class ParsedVoiceCommand {
  const ParsedVoiceCommand({
    required this.rawText,
    required this.query,
    required this.action,
    required this.filter,
    required this.looksLikeLyrics,
  });

  final String rawText;
  final String query;
  final VoiceIntentAction action;
  final SearchVariationFilter filter;
  final bool looksLikeLyrics;
}

class VoiceCommandParser {
  static final RegExp _spaces = RegExp(r'\s+');

  static ParsedVoiceCommand parse(String rawInput) {
    final raw = rawInput.trim();
    if (raw.isEmpty) {
      return const ParsedVoiceCommand(
        rawText: '',
        query: '',
        action: VoiceIntentAction.search,
        filter: SearchVariationFilter.allVariations,
        looksLikeLyrics: false,
      );
    }

    final lower = raw.toLowerCase().replaceAll(_spaces, ' ').trim();

    // Direct playback transport commands (no search needed)
    if (_matchesExact(lower, const [
      'пауза',
      'стоп',
      'зупини',
      'останови',
      'pause',
      'stop',
    ])) {
      return ParsedVoiceCommand(
        rawText: raw,
        query: '',
        action: VoiceIntentAction.pause,
        filter: SearchVariationFilter.allVariations,
        looksLikeLyrics: false,
      );
    }
    if (_matchesExact(lower, const [
      'продовж',
      'продолжи',
      'грай',
      'играй',
      'resume',
      'play',
    ])) {
      return ParsedVoiceCommand(
        rawText: raw,
        query: '',
        action: VoiceIntentAction.resume,
        filter: SearchVariationFilter.allVariations,
        looksLikeLyrics: false,
      );
    }
    if (_matchesExact(lower, const [
      'далі',
      'дальше',
      'наступний',
      'наступна',
      'следующий',
      'следующая',
      'next',
      'skip',
    ])) {
      return ParsedVoiceCommand(
        rawText: raw,
        query: '',
        action: VoiceIntentAction.next,
        filter: SearchVariationFilter.allVariations,
        looksLikeLyrics: false,
      );
    }
    if (_matchesExact(lower, const [
      'назад',
      'попередній',
      'попередня',
      'предыдущий',
      'предыдущая',
      'previous',
      'back',
    ])) {
      return ParsedVoiceCommand(
        rawText: raw,
        query: '',
        action: VoiceIntentAction.previous,
        filter: SearchVariationFilter.allVariations,
        looksLikeLyrics: false,
      );
    }

    var action = VoiceIntentAction.search;
    var working = raw;
    var looksLikeLyrics = false;

    // Detect action prefixes
    const playPrefixes = [
      'включи ',
      'увімкни ',
      'включі ',
      'постав ',
      'поставь ',
      'запусти ',
      'грай ',
      'играй ',
      'play ',
    ];
    const queuePrefixes = [
      'додай в чергу ',
      'добавь в очередь ',
      'в чергу ',
      'в очередь ',
      'queue ',
    ];
    const searchPrefixes = [
      'знайди пісню де співають ',
      'найди песню где поют ',
      'пісня де співають ',
      'песня где поют ',
      'знайди пісню ',
      'найди песню ',
      'знайди трек ',
      'найди трек ',
      'знайди музику ',
      'найди музыку ',
      'знайди ',
      'найди ',
      'пошукай ',
      'поищи ',
      'find song ',
      'find ',
      'search ',
    ];

    final lowWork = working.toLowerCase();
    for (final p in queuePrefixes) {
      if (lowWork.startsWith(p)) {
        action = VoiceIntentAction.queueFirst;
        working = working.substring(p.length).trim();
        break;
      }
    }
    if (action == VoiceIntentAction.search) {
      for (final p in playPrefixes) {
        if (lowWork.startsWith(p)) {
          action = VoiceIntentAction.playFirst;
          working = working.substring(p.length).trim();
          break;
        }
      }
    }

    final lowAfterAction = working.toLowerCase();
    for (final p in searchPrefixes) {
      if (lowAfterAction.startsWith(p)) {
        if (p.contains('співають') || p.contains('поют')) {
          looksLikeLyrics = true;
        }
        working = working.substring(p.length).trim();
        break;
      }
    }

    // Detect requested variation filter
    final lw = working.toLowerCase();
    var filter = SearchVariationFilter.allVariations;
    if (lw.contains('hardtekk') || lw.contains('хардтек') || lw.contains('текк')) {
      filter = SearchVariationFilter.hardtekk;
    } else if (lw.contains('slowed') ||
        lw.contains('повільніше') ||
        lw.contains('медленнее') ||
        lw.contains('слоу') ||
        lw.contains('реверб')) {
      filter = SearchVariationFilter.slowed;
    } else if (lw.contains('sped up') ||
        lw.contains('швидше') ||
        lw.contains('быстрее') ||
        lw.contains('найткор') ||
        lw.contains('nightcore')) {
      filter = SearchVariationFilter.spedUp;
    } else if (lw.contains('phonk') ||
        lw.contains('фонк') ||
        lw.contains('бас') ||
        lw.contains('bass')) {
      filter = SearchVariationFilter.phonkBass;
    } else if (lw.contains('remix') ||
        lw.contains('ремікс') ||
        lw.contains('ремикс')) {
      filter = SearchVariationFilter.remix;
    } else if (lw.contains('оригінал') ||
        lw.contains('оригинал') ||
        lw.contains('original')) {
      filter = SearchVariationFilter.original;
    }

    final wordCount =
        working.split(_spaces).where((w) => w.isNotEmpty).length;
    if (wordCount >= 4 && filter == SearchVariationFilter.allVariations) {
      looksLikeLyrics = true;
    }

    return ParsedVoiceCommand(
      rawText: raw,
      query: working.isEmpty ? raw : working,
      action: action,
      filter: filter,
      looksLikeLyrics: looksLikeLyrics,
    );
  }

  static bool _matchesExact(String value, List<String> candidates) {
    for (final c in candidates) {
      if (value == c) return true;
    }
    return false;
  }
}
