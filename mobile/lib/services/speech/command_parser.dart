/// Voice intents. Keywords are matched in the user's language; the fallback is
/// English. This parser is pure and unit tested.
enum VoiceCommand {
  startVision,
  stopVision,
  startNavigation,
  rememberRoute,
  returnHome,
  describeSurroundings,
  readText,
  repeatLast,
  stopAssistance,
  emergency,
  openSettings,
  unknown,
}

class VoiceCommandMatch {
  const VoiceCommandMatch(this.command, this.matchedPhrase, this.rawText);

  final VoiceCommand command;
  final String matchedPhrase;
  final String rawText;

  @override
  String toString() => '${command.name} ("$matchedPhrase")';
}

/// Phrases per command. Keep them short and speaker friendly.
const Map<VoiceCommand, List<String>> commandPhrases = {
  VoiceCommand.startVision: [
    'start vision',
    'start the camera',
    'open vision',
    'enable vision',
    'iniciar visión',
    'visión activada',
    'activer la vision',
    'vision starten',
  ],
  VoiceCommand.stopVision: [
    'stop vision',
    'stop the camera',
    'close vision',
    'detener visión',
    'arrêter la vision',
    'vision stoppen',
  ],
  VoiceCommand.startNavigation: [
    'start navigation',
    'navigate',
    'start guidance',
    'iniciar navegación',
    'navigation starten',
  ],
  VoiceCommand.rememberRoute: [
    'remember this route',
    'record this route',
    'record route',
    'save this route',
    'guardar ruta',
    'enregistrer le trajet',
  ],
  VoiceCommand.returnHome: [
    'return home',
    'go back to the start',
    'take me back',
    'return to start',
    'volver al inicio',
    'retour au départ',
  ],
  VoiceCommand.describeSurroundings: [
    'describe my surroundings',
    'describe the scene',
    'what is in front of me',
    'what is around me',
    'describe surroundings',
    'describir el entorno',
    'décrire les environs',
  ],
  VoiceCommand.readText: [
    'read this text',
    'read the sign',
    'read this',
    'read text',
    'leer el texto',
    'lire le texte',
  ],
  VoiceCommand.repeatLast: [
    'repeat last instruction',
    'repeat that',
    'say that again',
    'repeat',
    'repetir',
    'répéter',
  ],
  VoiceCommand.stopAssistance: [
    'stop assistance',
    'stop everything',
    'stop the app',
    'detener asistencia',
    'arrêter l assistance',
  ],
  VoiceCommand.emergency: [
    'call emergency',
    'emergency',
    'help me',
    'call for help',
    'emergencia',
    'urgence',
  ],
  VoiceCommand.openSettings: [
    'open settings',
    'settings',
    'abrir ajustes',
    'paramètres',
  ],
};

VoiceCommandMatch parseVoiceCommand(String input) {
  final normalized = _normalize(input);
  if (normalized.isEmpty) {
    return VoiceCommandMatch(VoiceCommand.unknown, '', input);
  }

  // Longest phrases first so "stop vision" wins over "stop assistance".
  final candidates = <({VoiceCommand command, String phrase})>[];
  for (final entry in commandPhrases.entries) {
    for (final phrase in entry.value) {
      candidates.add((command: entry.key, phrase: _normalize(phrase)));
    }
  }
  candidates.sort((a, b) => b.phrase.length.compareTo(a.phrase.length));

  for (final candidate in candidates) {
    if (normalized == candidate.phrase ||
        normalized.contains(candidate.phrase) ||
        _closeEnough(normalized, candidate.phrase)) {
      return VoiceCommandMatch(candidate.command, candidate.phrase, input);
    }
  }
  return VoiceCommandMatch(VoiceCommand.unknown, '', input);
}

String _normalize(String input) => input
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9á é í ó ú ü ñ à â ç è ê î ô û ß]'), ' ')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

bool _closeEnough(String spoken, String phrase) {
  if (phrase.length < 8) return false;
  final spokenWords = spoken.split(' ');
  final phraseWords = phrase.split(' ');
  if (spokenWords.length < phraseWords.length) return false;
  var matched = 0;
  for (var i = 0; i < phraseWords.length && i < spokenWords.length; i++) {
    if (_levenshtein(spokenWords[i], phraseWords[i]) <= 1) matched++;
  }
  return matched >= phraseWords.length - 1;
}

int _levenshtein(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  final previous = List<int>.generate(b.length + 1, (i) => i);
  final current = List<int>.filled(b.length + 1, 0);
  for (var i = 0; i < a.length; i++) {
    current[0] = i + 1;
    for (var j = 0; j < b.length; j++) {
      final cost = a.codeUnitAt(i) == b.codeUnitAt(j) ? 0 : 1;
      final deletion = previous[j + 1] + 1;
      final insertion = current[j] + 1;
      final substitution = previous[j] + cost;
      current[j + 1] = [deletion, insertion, substitution].reduce((x, y) => x < y ? x : y);
    }
    previous.setAll(0, current);
  }
  return previous[b.length];
}
