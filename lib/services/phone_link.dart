import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../core/l10n.dart';
import '../core/theme.dart';
import '../data/app_state.dart';
import '../data/models.dart';

typedef Alerts = ({bool allowed, bool onTime});
typedef ScannedPages = ({List<String> pages, String? pdf});

class ScannerUnavailable implements Exception {
  const ScannerUnavailable();
}

class PhoneLink {
  static const _channel = MethodChannel('auvia/phone');
  static String? _sent;

  static Future<T?> _ask<T>(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    } on PlatformException catch (error) {
      debugPrint('$method failed: ${error.message}');
      return null;
    }
  }

  static String agenda(AppState state) {
    String text(String key) => translate(state.langCode, key);
    final ended = DateTime.now().subtract(const Duration(minutes: 1));
    return jsonEncode({
      'remindersName': text('remindersT'),
      'tasksName': text('tasks'),
      'silent': text('silentL'),
      'snooze': text('snooze5'),
      'done': text('doneA'),
      'reminders': [
        for (final reminder in state.reminders)
          {
            'id': reminder.id,
            'title': reminder.title,
            'at': reminder.when.millisecondsSinceEpoch,
            'repeat': reminder.repeat.name,
          },
        for (final task
            in state.openTasks
                .where((task) => task.dueTime?.isAfter(ended) ?? false)
                .take(100))
          {
            'id': 'task:${task.id}',
            'title': task.title,
            'at': task.dueTime!.millisecondsSinceEpoch,
            'repeat': RepeatMode.never.name,
            'task': true,
          },
      ],
      'tasks': [
        for (final task in state.openTasks.take(50))
          {
            'title': task.title,
            'due': task.dueTime?.millisecondsSinceEpoch ?? 0,
          },
      ],
      'widget': {
        'title': text('today'),
        'empty': text('allClear'),
        'scan': text('scan'),
        'add': text('newTask'),
        'back': AppColors.surface.toARGB32(),
        'text': AppColors.textPrimary.toARGB32(),
        'faint': AppColors.textSecondary.toARGB32(),
        'accent': AppColors.accentSoft.toARGB32(),
      },
    });
  }

  static Future<void> update(AppState state) async {
    final fresh = agenda(state);
    if (fresh == _sent) return;
    _sent = fresh;
    await _ask<void>('agenda', fresh);
  }

  static Future<Alerts> alerts() async {
    final found = await _ask<Map<Object?, Object?>>('alerts');
    return (
      allowed: found?['allowed'] != false,
      onTime: found?['onTime'] != false,
    );
  }

  static Future<void> allowOnTime() => _ask<void>('allowOnTime');

  static Future<String?> firstRoute(ValueChanged<String> onOpen) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'open') onOpen(call.arguments as String);
    });
    return _ask<String>('route');
  }

  static Future<ScannedPages?> scan() async {
    final Map<Object?, Object?>? found;
    try {
      found = await _channel.invokeMethod('scan');
    } on MissingPluginException {
      throw const ScannerUnavailable();
    } on PlatformException {
      throw const ScannerUnavailable();
    }
    if (found == null) return null;
    return (
      pages: (found['pages']! as List).cast<String>(),
      pdf: found['pdf'] as String?,
    );
  }
}
