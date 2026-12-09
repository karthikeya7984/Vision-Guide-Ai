import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:visionguide_ai/core/errors/app_failure.dart';
import 'package:visionguide_ai/services/ai/backend_client.dart';

void main() {
  final jpeg = Uint8List.fromList(List<int>.generate(32, (index) => index));

  test('describeScene returns the provider text', () async {
    late http.Request captured;
    final client = BackendClient(
      baseUrl: 'https://example.test',
      httpClient: MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'text': 'A table with two chairs on the right.',
            'provider': 'openai',
            'model': 'test-model',
            'latency_ms': 250,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );

    final reply = await client.describeScene(
      jpeg: jpeg,
      language: 'en-US',
      detail: 'brief',
    );

    expect(reply.text, 'A table with two chairs on the right.');
    expect(reply.provider, 'openai');
    expect(reply.latencyMs, 250);
    expect(captured.url.path, '/api/v1/ai/describe-scene');
    final body = jsonDecode(captured.body) as Map<String, dynamic>;
    expect(body['language'], 'en');
    expect(body['detail'], 'brief');
    expect(body['image_base64'], base64Encode(jpeg));
  });

  test('askQuestion uses the question endpoint', () async {
    late http.Request captured;
    final client = BackendClient(
      baseUrl: 'https://example.test',
      httpClient: MockClient((request) async {
        captured = request;
        return http.Response(
          jsonEncode({
            'text': 'The door is on your left.',
            'provider': 'openai',
            'model': 'm',
            'latency_ms': 100,
          }),
          200,
        );
      }),
    );

    final reply = await client.describeScene(
      jpeg: jpeg,
      question: 'Where is the door?',
      language: 'en-US',
    );
    expect(reply.text, contains('door'));
    expect(captured.url.path, '/api/v1/ai/ask-question');
    expect(jsonDecode(captured.body)['question'], 'Where is the door?');
  });

  test('a disabled cloud provider becomes a clear AppFailure', () async {
    final client = BackendClient(
      baseUrl: 'https://example.test',
      httpClient: MockClient((request) async {
        return http.Response(
          jsonEncode({
            'detail': {
              'code': 'AI_PROVIDER_NOT_CONFIGURED',
              'message': 'Not configured',
            }
          }),
          503,
        );
      }),
    );

    await expectLater(
      client.describeScene(jpeg: jpeg, language: 'en-US'),
      throwsA(
        isA<AppFailure>().having(
          (failure) => failure.code,
          'code',
          AppFailures.cloudAiNotConfigured.code,
        ),
      ),
    );
  });

  test('a server error becomes a spoken failure', () async {
    final client = BackendClient(
      baseUrl: 'https://example.test',
      httpClient: MockClient((request) async => http.Response('{}', 500)),
    );
    await expectLater(
      client.describeScene(jpeg: jpeg, language: 'en-US'),
      throwsA(isA<AppFailure>()),
    );
  });

  test('syncRoutes posts the route payload', () async {
    late http.Request captured;
    final client = BackendClient(
      baseUrl: 'https://example.test',
      httpClient: MockClient((request) async {
        captured = request;
        return http.Response(jsonEncode({'synced': 1, 'routes': []}), 200);
      }),
    );

    await client.syncRoutes([]);
    expect(captured.url.path, '/api/v1/routes/sync');
    expect(jsonDecode(captured.body), {'routes': []});
  });

  test('health reports an unreachable server without throwing', () async {
    final client = BackendClient(
      baseUrl: 'https://example.test',
      httpClient: MockClient((request) async => http.Response('nope', 500)),
    );
    final health = await client.health();
    expect(health.reachable, isFalse);
    expect(health.aiConfigured, isFalse);
  });
}
