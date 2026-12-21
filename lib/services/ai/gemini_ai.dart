import 'dart:async';
import 'dart:io';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:http/http.dart' show ClientException;

import 'ai_engine.dart';

typedef AiStream = Stream<String> Function(String model, AiRequest request);

class GeminiAi implements AiEngine {
  static const models = [
    'gemini-3.5-flash-lite',
    'gemini-3.1-flash-lite',
    'gemini-3.8-flash',
  ];
  static const _thinkingTokens = 1500;
  static const _patience = Duration(seconds: 40);

  final AiStream _stream;

  GeminiAi({AiStream? stream}) : _stream = stream ?? _ask;

  @override
  int get promptBudget => 12000;

  @override
  Future<String> answer(
    AiRequest request, {
    void Function(String text)? onText,
  }) async {
    var reason = AiFailure.failed;
    for (final model in models) {
      final reply = StringBuffer();
      try {
        await for (final text in _stream(model, request).timeout(_patience)) {
          reply.write(text);
          onText?.call(reply.toString().trim());
        }
        final answer = reply.toString().trim();
        if (answer.isNotEmpty) return answer;
      } on QuotaExceeded {
        reason = AiFailure.busy;
      } on SocketException {
        throw const AiException(AiFailure.noInternet);
      } on ClientException {
        throw const AiException(AiFailure.noInternet);
      } on Exception {
        continue;
      }
    }
    throw AiException(reason);
  }

  static Stream<String> _ask(String model, AiRequest request) =>
      FirebaseAI.googleAI()
          .generativeModel(
            model: model,
            systemInstruction: Content.system(request.instructions),
            generationConfig: GenerationConfig(
              maxOutputTokens: request.maxReplyTokens + _thinkingTokens,
              thinkingConfig: ThinkingConfig.withThinkingLevel(
                ThinkingLevel.low,
              ),
            ),
          )
          .generateContentStream([
            for (final turn in request.turns)
              turn.fromUser
                  ? Content.text(turn.text)
                  : Content.model([TextPart(turn.text)]),
          ])
          .map((part) => part.text ?? '');
}
