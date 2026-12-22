import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'ai_engine.dart';

typedef ProveSignIn = Future<String?> Function({bool fresh});

class DahlAi implements AiEngine {
  static final _server = Uri.https('auvia-ai.maxxo-cart.workers.dev', '/chat');
  static const _patience = Duration(seconds: 60);

  final ProveSignIn _signIn;
  final http.Client Function() _connect;

  DahlAi(this._signIn, {http.Client Function()? connect})
    : _connect = connect ?? http.Client.new;

  @override
  int get promptBudget => 12000;

  @override
  Future<String> answer(
    AiRequest request, {
    void Function(String text)? onText,
  }) async {
    final client = _connect();
    try {
      return await _ask(client, request, onText) ??
          await _ask(client, request, onText) ??
          (throw const AiException(AiFailure.failed));
    } on SocketException {
      throw const AiException(AiFailure.noInternet);
    } on http.ClientException {
      throw const AiException(AiFailure.noInternet);
    } on TimeoutException {
      throw const AiException(AiFailure.failed);
    } on FormatException {
      throw const AiException(AiFailure.failed);
    } finally {
      client.close();
    }
  }

  Future<String?> _ask(
    http.Client client,
    AiRequest request,
    void Function(String text)? onText,
  ) async {
    var response = await _send(client, request);
    if (response.statusCode == 401 || response.statusCode == 403) {
      response = await _send(client, request, fresh: true);
    }
    final failure = switch (response.statusCode) {
      200 => null,
      402 => AiFailure.plan,
      403 => AiFailure.unconfirmed,
      429 => AiFailure.busy,
      503 => AiFailure.crowded,
      _ => AiFailure.failed,
    };
    if (failure != null) throw AiException(failure);

    final raw = StringBuffer();
    var complete = false;
    final lines = response.stream
        .timeout(_patience)
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    await for (final line in lines) {
      if (!line.startsWith('data:')) continue;
      final data = line.substring(5).trim();
      if (data == '[DONE]') {
        complete = true;
        break;
      }
      final text = _textOf(data);
      if (text.isEmpty) continue;
      raw.write(text);
      final shown = _plain(raw.toString());
      if (shown.isNotEmpty) onText?.call(shown);
    }
    final answer = _plain(raw.toString());
    return complete && answer.isNotEmpty ? answer : null;
  }

  Future<http.StreamedResponse> _send(
    http.Client client,
    AiRequest request, {
    bool fresh = false,
  }) async {
    final token = await _signIn(fresh: fresh);
    if (token == null) throw const AiException(AiFailure.noInternet);
    final message = http.Request('POST', _server)
      ..headers['Authorization'] = 'Bearer $token'
      ..headers['Content-Type'] = 'application/json'
      ..body = jsonEncode({
        'messages': [
          {'role': 'system', 'content': request.instructions},
          for (final turn in request.turns)
            {
              'role': turn.fromUser ? 'user' : 'assistant',
              'content': turn.text,
            },
        ],
      });
    return client.send(message).timeout(_patience);
  }

  static String _plain(String raw) =>
      withoutThinking(raw)
          .replaceAll('**', '')
          .replaceAll(RegExp(r'^#+ +', multiLine: true), '');

  static String _textOf(String data) => switch (jsonDecode(data)) {
    {'choices': [{'delta': {'content': final String text}}, ...]} => text,
    _ => '',
  };
}
