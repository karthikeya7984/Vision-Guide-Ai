import 'package:flutter_test/flutter_test.dart';
import 'package:visionguide_ai/services/speech/command_parser.dart';

void main() {
  group('parseVoiceCommand', () {
    test('parses the exact commands from the specification', () {
      expect(parseVoiceCommand('Start Vision.').command, VoiceCommand.startVision);
      expect(parseVoiceCommand('stop vision').command, VoiceCommand.stopVision);
      expect(parseVoiceCommand('Start Navigation').command, VoiceCommand.startNavigation);
      expect(parseVoiceCommand('Remember This Route').command, VoiceCommand.rememberRoute);
      expect(parseVoiceCommand('Return Home').command, VoiceCommand.returnHome);
      expect(
        parseVoiceCommand('Describe my surroundings').command,
        VoiceCommand.describeSurroundings,
      );
      expect(parseVoiceCommand('Read this text').command, VoiceCommand.readText);
      expect(
        parseVoiceCommand('Repeat last instruction').command,
        VoiceCommand.repeatLast,
      );
      expect(
        parseVoiceCommand('Stop assistance').command,
        VoiceCommand.stopAssistance,
      );
    });

    test('longer phrase wins over a shorter one', () {
      final match = parseVoiceCommand('please stop vision now');
      expect(match.command, VoiceCommand.stopVision);
    });

    test('tolerates one small recognition error', () {
      final match = parseVoiceCommand('start vison');
      expect(match.command, VoiceCommand.startVision);
    });

    test('returns unknown for unrelated speech', () {
      final match = parseVoiceCommand('what is the weather tomorrow');
      expect(match.command, VoiceCommand.unknown);
    });

    test('understands a Spanish phrase', () {
      expect(parseVoiceCommand('iniciar visión').command, VoiceCommand.startVision);
    });
  });
}
