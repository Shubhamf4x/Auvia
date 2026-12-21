import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

class WrongPassword implements Exception {
  const WrongPassword();
}

class VaultKey {
  static final _cipher = AesGcm.with256bits();
  static const _rounds = 600000;

  final String id;
  final Uint8List bytes;
  const VaultKey(this.id, this.bytes);

  static Uint8List _random(int length) {
    final random = Random.secure();
    return Uint8List.fromList([
      for (var i = 0; i < length; i++) random.nextInt(256),
    ]);
  }

  static VaultKey create() =>
      VaultKey(base64Url.encode(_random(9)), _random(32));

  Future<Map<String, Object?>> lock(
    String password, {
    int rounds = _rounds,
  }) async {
    final salt = _random(16);
    final derived = await compute(_derive, (password, salt, rounds));
    return {
      'id': id,
      'salt': base64.encode(salt),
      'rounds': rounds,
      'locked': base64.encode(await _seal(derived, 'key:$id', bytes)),
    };
  }

  static Future<VaultKey> unlock(
    Map<String, dynamic> saved,
    String password,
  ) async {
    final id = saved['id'] as String;
    final derived = await compute(_derive, (
      password,
      base64.decode(saved['salt'] as String),
      saved['rounds'] as int,
    ));
    try {
      return VaultKey(
        id,
        await _open(derived, 'key:$id', base64.decode(saved['locked'])),
      );
    } on SecretBoxAuthenticationError {
      throw const WrongPassword();
    }
  }

  Future<Uint8List> seal(String name, List<int> data) =>
      compute(_sealTask, (bytes, name, data));

  Future<Uint8List> open(String name, List<int> data) =>
      compute(_openTask, (bytes, name, data));

  static Future<Uint8List> _derive((String, List<int>, int) job) async {
    final (password, salt, rounds) = job;
    final key = await Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: rounds,
      bits: 256,
    ).deriveKeyFromPassword(password: password, nonce: salt);
    return Uint8List.fromList(await key.extractBytes());
  }

  static Future<Uint8List> _sealTask((Uint8List, String, List<int>) job) =>
      _seal(job.$1, job.$2, job.$3);

  static Future<Uint8List> _openTask((Uint8List, String, List<int>) job) =>
      _open(job.$1, job.$2, job.$3);

  static Future<Uint8List> _seal(
    List<int> key,
    String name,
    List<int> data,
  ) async {
    final box = await _cipher.encrypt(
      data,
      secretKey: SecretKey(key),
      aad: utf8.encode(name),
    );
    return box.concatenation();
  }

  static Future<Uint8List> _open(
    List<int> key,
    String name,
    List<int> data,
  ) async => Uint8List.fromList(
    await _cipher.decrypt(
      SecretBox.fromConcatenation(data, nonceLength: 12, macLength: 16),
      secretKey: SecretKey(key),
      aad: utf8.encode(name),
    ),
  );
}
