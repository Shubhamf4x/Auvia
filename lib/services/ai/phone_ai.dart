import 'dart:async';
import 'dart:ffi' show Abi;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_edge_ai/flutter_edge_ai.dart' as edge;
import 'package:flutter_edge_ai_litertlm/flutter_edge_ai_litertlm.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ai_engine.dart';

enum PhoneAiStatus {
  checking,
  unsupported,
  missing,
  downloading,
  ready,
  crashed,
}

abstract class PhoneAi extends ChangeNotifier implements AiEngine {
  PhoneAiStatus get status;
  int get progress;
  int get downloadBytes;
  bool get downloadFailed;

  Future<void> start();
  Future<void> download();
  void cancelDownload();
  Future<void> remove();
}

class LocalModelAi extends PhoneAi {
  static const _device = MethodChannel('auvia/device');
  static final _model = LiteRtLmModels.qwen3_5_0_8b.mixed48H1024;
  static const _contextTokens = 4096;
  static const _idleLimit = Duration(minutes: 2);
  static const _stallLimit = Duration(seconds: 75);
  static const _maxReconnects = 3;
  static const _kLoading = 'alu_ai_loading';

  PhoneAiStatus _status = PhoneAiStatus.checking;
  int _progress = 0;
  bool _downloadFailed = false;
  bool _cancelled = false;
  edge.CancelToken? _cancel;
  edge.InferenceModel? _loaded;
  Timer? _idle;
  Future<void> _queue = Future.value();

  @override
  PhoneAiStatus get status => _status;

  @override
  int get progress => _progress;

  @override
  int get downloadBytes => _model.file.sizeBytes;

  @override
  bool get downloadFailed => _downloadFailed;

  @override
  int get promptBudget => 2400;

  void _set(PhoneAiStatus status) {
    _status = status;
    notifyListeners();
  }

  @override
  Future<void> start() async {
    try {
      if (Abi.current() != Abi.androidArm64 ||
          await _device.invokeMethod<bool>('canRunAi') != true) {
        return _set(PhoneAiStatus.unsupported);
      }
      await edge.FlutterEdgeAi.initialize(
        inferenceEngines: const [LiteRtLmEngine()],
      );
      final installed = await edge.FlutterEdgeAi.isModelInstalled(
        _model.file.installFilename,
      );
      if (!installed || !edge.FlutterEdgeAi.hasActiveModel()) {
        return _set(PhoneAiStatus.missing);
      }
      final preferences = await SharedPreferences.getInstance();
      _set(
        preferences.getBool(_kLoading) ?? false
            ? PhoneAiStatus.crashed
            : PhoneAiStatus.ready,
      );
    } catch (_) {
      _set(PhoneAiStatus.unsupported);
    }
  }

  @override
  Future<void> download() async {
    if (_status != PhoneAiStatus.missing) return;
    _progress = 0;
    _downloadFailed = false;
    _cancelled = false;
    _set(PhoneAiStatus.downloading);
    for (var reconnects = 0; ; reconnects++) {
      final stalled = await _install(watch: reconnects < _maxReconnects);
      if (!stalled) return;
    }
  }

  Future<bool> _install({required bool watch}) async {
    final cancel = _cancel = edge.CancelToken();
    final stall = watch
        ? Timer(_stallLimit, () {
            if (_progress == 0) cancel.cancel();
          })
        : null;
    try {
      await edge.FlutterEdgeAi.installModelFromCatalog(_model)
          .withCancelToken(cancel)
          .withProgress((percent) {
            if (percent == _progress) return;
            _progress = percent;
            notifyListeners();
          })
          .install();
      _set(PhoneAiStatus.ready);
    } catch (_) {
      if (cancel.isCancelled && !_cancelled) return true;
      _downloadFailed = !_cancelled;
      _set(PhoneAiStatus.missing);
    } finally {
      stall?.cancel();
    }
    return false;
  }

  @override
  void cancelDownload() {
    _cancelled = true;
    _cancel?.cancel();
  }

  @override
  Future<void> remove() async {
    _set(PhoneAiStatus.missing);
    await _unload();
    await edge.FlutterEdgeAi.uninstallModel(_model.file.installFilename);
    await (await SharedPreferences.getInstance()).remove(_kLoading);
  }

  Future<edge.InferenceModel> _load() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_kLoading, true);
    try {
      return await edge.FlutterEdgeAi.getActiveModel(
        maxTokens: _contextTokens,
        preferredBackend: edge.PreferredBackend.cpu,
      );
    } finally {
      await preferences.remove(_kLoading);
    }
  }

  Future<void> _unload() async {
    _idle?.cancel();
    final model = _loaded;
    _loaded = null;
    await model?.close();
  }

  @override
  Future<String> answer(
    AiRequest request, {
    void Function(String text)? onText,
  }) {
    final result = _queue.then((_) => _answer(request, onText));
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<String> _answer(
    AiRequest request,
    void Function(String text)? onText,
  ) async {
    if (_status != PhoneAiStatus.ready) {
      throw const AiException(AiFailure.notReady);
    }
    _idle?.cancel();
    try {
      final model = _loaded ??= await _load();
      final chat = await model.openChat(
        temperature: 0.2,
        systemInstruction: request.instructions,
        maxOutputTokens: request.maxReplyTokens,
      );
      try {
        for (final turn in request.turns) {
          await chat.addQueryChunk(
            edge.Message.text(text: turn.text, isUser: turn.fromUser),
          );
        }
        final reply = StringBuffer();
        await for (final part in chat.generateChatResponseAsync()) {
          if (part is! edge.TextResponse) continue;
          reply.write(part.token);
          final text = withoutThinking(reply.toString());
          if (text.isNotEmpty) onText?.call(text);
        }
        final text = withoutThinking(reply.toString());
        if (text.isEmpty) throw const AiException(AiFailure.failed);
        return text;
      } finally {
        await chat.close();
      }
    } on AiException {
      rethrow;
    } catch (_) {
      await _unload();
      throw const AiException(AiFailure.failed);
    } finally {
      _idle = Timer(_idleLimit, _unload);
    }
  }
}
