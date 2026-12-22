import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../ai/dahl_ai.dart' show ProveSignIn;

enum VaultFailure {
  noInternet('errNetwork'),
  unconfirmed('openLink'),
  full('backupFull'),
  replaced('backupGone'),
  plan('planNeeded'),
  failed('backupFailed');

  final String messageKey;
  const VaultFailure(this.messageKey);
}

class VaultException implements Exception {
  final VaultFailure reason;
  const VaultException(this.reason);
}

typedef VaultInfo = ({Map<String, dynamic>? key, int used, int limit});
typedef VaultRecord = ({String id, String? data});
typedef VaultPage = ({List<VaultRecord> records, int rev, bool more});

class VaultApi {
  static final server = Uri.https('auvia-ai.maxxo-cart.workers.dev', '/vault');
  static const _patience = Duration(seconds: 60);

  final ProveSignIn _signIn;
  final http.Client _client;
  final Uri _base;

  VaultApi(this._signIn, {http.Client? client, Uri? base})
    : _client = client ?? http.Client(),
      _base = base ?? server;

  Future<http.Response> _send(
    String method,
    String path, {
    String? key,
    Object? json,
    List<int>? bytes,
    String? token,
    Map<String, String>? query,
  }) async {
    Future<http.Response> attempt(bool fresh) async {
      final proof = token ?? await _signIn(fresh: fresh);
      if (proof == null) throw const VaultException(VaultFailure.failed);
      final request =
          http.Request(
              method,
              _base.replace(path: '${_base.path}$path', queryParameters: query),
            )
            ..headers['Authorization'] = 'Bearer $proof'
            ..headers.addAll({'X-Vault-Key': ?key});
      if (bytes != null) request.bodyBytes = bytes;
      if (json != null) request.body = jsonEncode(json);
      final streamed = await _client.send(request).timeout(_patience);
      return http.Response.fromStream(streamed).timeout(_patience);
    }

    try {
      var response = await attempt(false);
      if (response.statusCode == 401 || response.statusCode == 403) {
        response = await attempt(true);
      }
      final failure = switch (response.statusCode) {
        200 || 404 => null,
        402 => VaultFailure.plan,
        403 => VaultFailure.unconfirmed,
        409 => VaultFailure.replaced,
        413 => VaultFailure.full,
        _ => VaultFailure.failed,
      };
      if (failure != null) throw VaultException(failure);
      return response;
    } on SocketException {
      throw const VaultException(VaultFailure.noInternet);
    } on http.ClientException {
      throw const VaultException(VaultFailure.noInternet);
    } on TimeoutException {
      throw const VaultException(VaultFailure.noInternet);
    }
  }

  static dynamic _read(http.Response response) {
    if (response.statusCode != 200) {
      throw const VaultException(VaultFailure.failed);
    }
    try {
      return jsonDecode(utf8.decode(response.bodyBytes));
    } on FormatException {
      throw const VaultException(VaultFailure.failed);
    }
  }

  Future<VaultInfo> info() async {
    final body = _read(await _send('GET', ''));
    return (
      key: body['key'] as Map<String, dynamic>?,
      used: body['used'] as int,
      limit: body['limit'] as int,
    );
  }

  Future<void> saveKey(Map<String, Object?> key) async =>
      _read(await _send('PUT', '/key', json: key));

  Future<void> erase({String? token}) async =>
      _read(await _send('DELETE', '', token: token));

  Future<VaultPage> changes(String key, int since) async {
    final body = _read(
      await _send('GET', '/changes', key: key, query: {'since': '$since'}),
    );
    return (
      records: [
        for (final record in body['records'] as List)
          (id: record['id'] as String, data: record['data'] as String?),
      ],
      rev: body['rev'] as int,
      more: body['more'] as bool,
    );
  }

  Future<void> save(String key, List<VaultRecord> records) async => _read(
    await _send(
      'POST',
      '/records',
      key: key,
      json: {
        'records': [
          for (final record in records) {'id': record.id, 'data': record.data},
        ],
      },
    ),
  );

  Future<Uint8List?> readPart(String key, String name, int part) async {
    final response = await _send('GET', '/files/$name/$part', key: key);
    return response.statusCode == 404 ? null : response.bodyBytes;
  }

  Future<void> savePart(
    String key,
    String name,
    int part,
    List<int> data,
  ) async =>
      _read(await _send('PUT', '/files/$name/$part', key: key, bytes: data));

  Future<void> removeFile(String key, String name) async =>
      _read(await _send('DELETE', '/files/$name', key: key));
}
