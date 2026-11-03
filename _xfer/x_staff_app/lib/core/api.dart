import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:http/http.dart' as http;

import 'config.dart';
import 'storage.dart';

/// A failed API call, already turned into words a person can act on.
class ApiException implements Exception {
  ApiException(this.message, {this.status = 0, this.code, this.fields = const {}, this.body = const {}});

  final String message;
  final int status;
  final String? code;
  final Map<String, List<String>> fields;
  final Map<String, dynamic> body;

  bool get isUnauthorised => status == 401;
  bool get isForbidden => status == 403;
  bool get isPlanLocked => status == 402;
  bool get isNotFound => status == 404;
  bool get isConflict => status == 409;
  bool get isOffline => status == 0;

  String? field(String name) => fields[name]?.first;

  @override
  String toString() => message;
}

/// Thin JSON client for /api/v1. Adds the token, the chosen house (X-Tenant) and,
/// for writes that ask for it, an Idempotency-Key so a retry never saves twice.
class Api {
  Api._();
  static final Api I = Api._();

  final http.Client _client = http.Client();

  /// Called when the token is rejected so the app can return to sign-in.
  void Function()? onUnauthorised;

  static String get baseUrl {
    final raw = (AppConfig.apiUrl.isNotEmpty ? AppConfig.apiUrl : (Store.serverUrl ?? '')).trim();
    return raw.endsWith('/') ? raw.substring(0, raw.length - 1) : raw;
  }

  static bool get hasServer => baseUrl.isNotEmpty;

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final q = <String, String>{};
    query?.forEach((k, v) {
      if (v == null) return;
      final s = v is bool ? (v ? '1' : '0') : v.toString();
      if (s.isNotEmpty) q[k] = s;
    });
    final p = path.startsWith('/') ? path : '/$path';
    return Uri.parse('$baseUrl/api/v1$p').replace(queryParameters: q.isEmpty ? null : q);
  }

  Map<String, String> _headers({bool json = true, String? idempotencyKey}) => {
        'Accept': 'application/json',
        if (json) 'Content-Type': 'application/json',
        if (Store.token != null) 'Authorization': 'Bearer ${Store.token}',
        if (Store.tenant != null) 'X-Tenant': Store.tenant!,
        if (idempotencyKey != null) 'Idempotency-Key': idempotencyKey,
      };

  /// A random key for one user action; reuse it when retrying that same action.
  static String newKey() {
    final r = Random.secure();
    return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  Future<Map<String, dynamic>> get(String path, {Map<String, dynamic>? query}) =>
      _send(() => _client.get(_uri(path, query), headers: _headers(json: false)));

  Future<Map<String, dynamic>> post(String path, {Object? body, bool idempotent = false, String? key}) {
    final k = key ?? (idempotent ? newKey() : null);
    return _send(() => _client.post(_uri(path), headers: _headers(idempotencyKey: k), body: jsonEncode(body ?? {})));
  }

  Future<Map<String, dynamic>> patch(String path, {Object? body}) =>
      _send(() => _client.patch(_uri(path), headers: _headers(), body: jsonEncode(body ?? {})));

  Future<Map<String, dynamic>> delete(String path) =>
      _send(() => _client.delete(_uri(path), headers: _headers(json: false)));

  /// Multipart POST: [fields] as text, [files] as {field: path}. Lists use "name[]".
  Future<Map<String, dynamic>> multipart(String path,
      {Map<String, String> fields = const {}, Map<String, List<String>> files = const {}, bool idempotent = false}) {
    return _send(() async {
      final req = http.MultipartRequest('POST', _uri(path))
        ..headers.addAll(_headers(json: false, idempotencyKey: idempotent ? newKey() : null))
        ..fields.addAll(fields);
      for (final e in files.entries) {
        for (final p in e.value) {
          req.files.add(await http.MultipartFile.fromPath(e.key, p));
        }
      }
      return http.Response.fromStream(await _client.send(req));
    });
  }

  Future<Map<String, dynamic>> _send(Future<http.Response> Function() call) async {
    if (!hasServer) throw ApiException('Set the server address first.');
    http.Response res;
    try {
      res = await call().timeout(AppConfig.timeout);
    } on TimeoutException {
      throw ApiException('The server took too long to answer. Check your connection and try again.');
    } on HandshakeException {
      final host = Uri.tryParse(baseUrl)?.host ?? baseUrl;
      throw ApiException(
        'The security certificate of $host could not be verified, so the app didn\'t connect. '
        'Check that the server\'s certificate is valid, matches this exact address and includes its intermediate certificates.',
        code: 'certificate',
      );
    } on SocketException {
      throw ApiException('Can\'t reach the server. Check your internet connection.');
    } on http.ClientException {
      throw ApiException('Can\'t reach the server. Check your internet connection.');
    }

    Map<String, dynamic> body = {};
    if (res.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(utf8.decode(res.bodyBytes));
        body = decoded is Map<String, dynamic> ? decoded : {'data': decoded};
      } catch (_) {
        if (res.statusCode >= 200 && res.statusCode < 300) {
          throw ApiException('The server sent an answer the app could not read.', status: res.statusCode);
        }
      }
    }

    if (res.statusCode >= 200 && res.statusCode < 300) return body;

    if (res.statusCode == 401) onUnauthorised?.call();
    throw _error(res.statusCode, body);
  }

  ApiException _error(int status, Map<String, dynamic> body) {
    final fields = <String, List<String>>{};
    final raw = body['field_errors'] ?? body['errors'];
    if (raw is Map) {
      raw.forEach((k, v) => fields[k.toString()] = v is List ? v.map((e) => e.toString()).toList() : [v.toString()]);
    }
    var message = (body['message'] ?? '').toString();
    if (fields.isNotEmpty && (message.isEmpty || message.startsWith('The given data'))) {
      message = fields.values.first.first;
    }
    if (message.isEmpty) {
      message = switch (status) {
        401 => 'Your session has ended. Please sign in again.',
        402 => 'This isn\'t included in your house\'s plan.',
        403 => 'Your role doesn\'t allow this.',
        404 => 'Not found. It may have been removed.',
        409 => 'This was changed by someone else. Refresh and try again.',
        419 || 429 => 'Too many attempts. Wait a minute and try again.',
        >= 500 => 'Something went wrong on the server. Try again shortly.',
        _ => 'Something went wrong ($status).',
      };
    }
    return ApiException(message, status: status, code: body['code']?.toString(), fields: fields, body: body);
  }
}
