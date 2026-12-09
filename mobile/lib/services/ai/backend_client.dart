import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import '../../config/app_config.dart';
import '../../core/errors/app_failure.dart';
import '../../core/utils/app_log.dart';
import '../../models/route_model.dart';

class AiReply {
  const AiReply({
    required this.text,
    required this.provider,
    required this.model,
    required this.latencyMs,
  });

  final String text;
  final String provider;
  final String model;
  final int latencyMs;
}

class BackendHealth {
  const BackendHealth({
    required this.reachable,
    required this.aiConfigured,
    required this.aiProvider,
    this.message = '',
  });

  final bool reachable;
  final bool aiConfigured;
  final String aiProvider;
  final String message;
}

/// Talks to the FastAPI backend. The API key is stored in the platform secure
/// storage, never in the source tree or in the SQLite database.
class BackendClient {
  BackendClient({
    String? baseUrl,
    http.Client? httpClient,
    FlutterSecureStorage? storage,
    Duration? timeout,
  })  : _baseUrl = (baseUrl ?? AppConfig.apiBaseUrl).replaceAll(RegExp(r'/$'), ''),
        _http = httpClient ?? http.Client(),
        _storage = storage ?? const FlutterSecureStorage(),
        _timeout = timeout ?? AppConfig.apiTimeout;

  static const String apiKeyStorageKey = 'visionguide_backend_key';

  final String _baseUrl;
  final http.Client _http;
  final FlutterSecureStorage _storage;
  final Duration _timeout;

  String get baseUrl => _baseUrl;

  Future<String?> readApiKey() async {
    try {
      return await _storage.read(key: apiKeyStorageKey);
    } catch (error) {
      AppLog.warn('Secure storage is not available', error: error);
      return null;
    }
  }

  Future<void> saveApiKey(String? key) async {
    try {
      if (key == null || key.isEmpty) {
        await _storage.delete(key: apiKeyStorageKey);
      } else {
        await _storage.write(key: apiKeyStorageKey, value: key);
      }
    } catch (error) {
      AppLog.warn('Secure storage write failed', error: error);
    }
  }

  Map<String, String> _headers({String? apiKey}) => {
        'Content-Type': 'application/json',
        if (apiKey != null && apiKey.isNotEmpty) 'X-API-Key': apiKey,
      };

  Uri _uri(String path) => Uri.parse('$_baseUrl${AppConfig.apiV1Prefix}$path');

  Future<Map<String, dynamic>> _send(
    Future<http.Response> Function() request,
    String operation,
  ) async {
    try {
      final response = await request().timeout(_timeout);
      final Map<String, dynamic> body = response.body.isEmpty
          ? <String, dynamic>{}
          : (jsonDecode(response.body) as Map<String, dynamic>);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return body;
      }
      throw _failureFor(response.statusCode, body);
    } on AppFailure {
      rethrow;
    } on TimeoutException {
      AppLog.warn('$operation timed out');
      throw AppFailures.cloudAiFailed;
    } on SocketException {
      throw AppFailures.networkUnavailable;
    } on http.ClientException {
      throw AppFailures.networkUnavailable;
    } on FormatException {
      AppLog.warn('$operation returned an invalid body');
      throw AppFailures.cloudAiFailed;
    }
  }

  AppFailure _failureFor(int status, Map<String, dynamic> body) {
    final detail = body['detail'];
    String? code;
    String? message;
    if (detail is Map<String, dynamic>) {
      code = detail['code'] as String?;
      message = detail['message'] as String?;
    } else if (detail is String) {
      message = detail;
    }

    if (status == 401 || status == 403) {
      return const AppFailure(
        'UNAUTHORIZED',
        'The server rejected the app key. Check the key in the privacy settings.',
      );
    }
    if (code == 'AI_PROVIDER_NOT_CONFIGURED' || code == 'OCR_UNAVAILABLE') {
      return AppFailures.cloudAiNotConfigured;
    }
    if (code == 'INVALID_IMAGE') {
      return const AppFailure('INVALID_IMAGE', 'The photo could not be used. Try again.');
    }
    if (status == 422) {
      return const AppFailure('INVALID_REQUEST', 'The request was not valid.');
    }
    if (status == 503) return AppFailures.cloudAiNotConfigured;
    if (status == 504 || status >= 500) return AppFailures.cloudAiFailed;
    return AppFailure(
      code ?? 'HTTP_$status',
      message ?? AppFailures.cloudAiFailed.spokenMessage,
    );
  }

  Future<AiReply> describeScene({
    required Uint8List jpeg,
    String? question,
    required String language,
    String detail = 'normal',
  }) async {
    final key = await readApiKey();
    final body = await _send(
      () => _http.post(
        _uri(question == null ? '/ai/describe-scene' : '/ai/ask-question'),
        headers: _headers(apiKey: key),
        body: jsonEncode({
          'image_base64': base64Encode(jpeg),
          'language': language.split('-').first,
          'detail': detail,
          if (question != null) 'question': question,
        }),
      ),
      'Scene description',
    );
    final text = (body['text'] as String?)?.trim() ?? '';
    if (text.isEmpty) throw AppFailures.cloudAiFailed;
    return AiReply(
      text: text,
      provider: body['provider'] as String? ?? 'cloud',
      model: body['model'] as String? ?? '',
      latencyMs: (body['latency_ms'] as num?)?.toInt() ?? 0,
    );
  }

  Future<BackendHealth> health() async {
    try {
      final response = await _http.get(_uri('/health')).timeout(_timeout);
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      return BackendHealth(
        reachable: response.statusCode == 200,
        aiConfigured: body['ai_configured'] == true,
        aiProvider: body['ai_provider'] as String? ?? 'none',
        message: body['status'] as String? ?? '',
      );
    } catch (error) {
      AppLog.debug('Backend health check failed: $error');
      return const BackendHealth(
        reachable: false,
        aiConfigured: false,
        aiProvider: 'none',
        message: 'The server is not reachable.',
      );
    }
  }

  Future<void> syncRoutes(List<SavedRoute> routes) async {
    final key = await readApiKey();
    await _send(
      () => _http.post(
        _uri('/routes/sync'),
        headers: _headers(apiKey: key),
        body: jsonEncode({'routes': routes.map((route) => route.toSyncJson()).toList()}),
      ),
      'Route sync',
    );
  }

  Future<List<Map<String, dynamic>>> fetchRoutes() async {
    final key = await readApiKey();
    final body = await _send(
      () => _http.get(_uri('/routes'), headers: _headers(apiKey: key)),
      'Route download',
    );
    final routes = body['routes'];
    if (routes is! List) return [];
    return routes.whereType<Map<String, dynamic>>().toList();
  }

  Future<void> deleteRemoteRoute(String routeId) async {
    final key = await readApiKey();
    await _send(
      () => _http.delete(_uri('/routes/$routeId'), headers: _headers(apiKey: key)),
      'Route deletion',
    );
  }

  void dispose() => _http.close();
}
