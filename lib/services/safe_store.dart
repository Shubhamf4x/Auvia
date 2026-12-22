import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class SafeStore {
  static const _channel = MethodChannel('auvia/safe');

  final SharedPreferences _plain;
  const SafeStore(this._plain);

  Future<String?> read(String name) async {
    final plain = _plain.get(name);
    if (plain != null) {
      final text = plain is List ? jsonEncode(plain) : '$plain';
      await write(name, text);
      return text;
    }
    try {
      return await _channel.invokeMethod<String>('read', {'name': name});
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> write(String name, String? text) async {
    try {
      await _channel.invokeMethod<void>('write', {'name': name, 'text': text});
    } on MissingPluginException {
      return _writePlain(name, text);
    } on PlatformException {
      return _writePlain(name, text);
    }
    if (_plain.containsKey(name)) await _plain.remove(name);
  }

  Future<void> _writePlain(String name, String? text) =>
      text == null ? _plain.remove(name) : _plain.setString(name, text);
}
