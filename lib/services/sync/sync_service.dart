import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';

import '../../data/app_state.dart';
import 'vault_api.dart';
import 'vault_crypto.dart';

class _Stopped implements Exception {
  const _Stopped();
}

class SyncService extends ChangeNotifier {
  static const _partSize = 1000000;
  static const _batchBytes = 700000;
  static const _maxFileBytes = 40000000;
  static const _eraseAttempts = 3;

  final AppState _state;
  final VaultApi _api;
  final int? rounds;

  SyncService(this._state, this._api, {this.rounds});

  VaultKey? _key;
  String? _space;
  int _cursor = 0;
  Map<String, String> _seen = {};
  Set<String> _stored = {};
  DateTime? lastBackup;
  VaultInfo? info;
  VaultFailure? failure;
  bool working = false;

  Timer? _soon;
  Future<void>? _running;
  bool _again = false;

  bool get isOn => _key != null && _space == _state.space;

  Future<void> start() async {
    _state.addListener(_onChange);
    await _load();
  }

  void _reset() {
    _cursor = 0;
    _seen = {};
    _stored = {};
    lastBackup = null;
  }

  Future<void> _load() async {
    final space = _space = _state.space;
    _soon?.cancel();
    _key = null;
    info = null;
    failure = null;
    _reset();
    notifyListeners();
    final saved = await _state.readPersonal(AppState.syncSettings);
    if (saved == null || _state.space != space || _space != space) return;
    final json = jsonDecode(saved) as Map<String, dynamic>;
    if ((json['account'] ?? _state.account?.email) != _state.account?.email) {
      return;
    }
    _key = VaultKey(json['id'], base64.decode(json['key']));
    _cursor = json['cursor'];
    _seen = (json['seen'] as Map).cast();
    _stored = (json['stored'] as List).cast<String>().toSet();
    lastBackup = DateTime.fromMillisecondsSinceEpoch(json['last'] ?? 0);
    notifyListeners();
    if (_running == null) {
      unawaited(sync());
    } else {
      _again = true;
    }
  }

  @override
  void dispose() {
    _soon?.cancel();
    _state.removeListener(_onChange);
    super.dispose();
  }

  Future<void> _save() async {
    if (_space != _state.space) return;
    final key = _key;
    await _state.writePersonal(
      AppState.syncSettings,
      key == null
          ? null
          : jsonEncode({
              'id': key.id,
              'key': base64.encode(key.bytes),
              'cursor': _cursor,
              'seen': _seen,
              'stored': _stored.toList(),
              'last': lastBackup?.millisecondsSinceEpoch,
            }),
    );
  }

  Future<T> _while<T>(VaultKey key, Future<T> work) async {
    final result = await work;
    if (_key != key || _space != _state.space) throw const _Stopped();
    return result;
  }

  void _onChange() {
    if (_state.space != _space) {
      unawaited(_load());
      return;
    }
    if (!isOn || _running != null) {
      _again = isOn;
      return;
    }
    _soon?.cancel();
    _soon = Timer(const Duration(seconds: 4), () => unawaited(sync()));
  }

  Future<void> loadInfo() async {
    try {
      info = await _api.info();
      failure = null;
    } on VaultException catch (error) {
      failure = error.reason;
    }
    notifyListeners();
  }

  Future<void> turnOn(String password) async {
    final space = _space;
    var saved = (await _api.info()).key;
    final VaultKey key;
    if (saved == null) {
      key = VaultKey.create();
      saved = rounds == null
          ? await key.lock(password)
          : await key.lock(password, rounds: rounds!);
      await _api.saveKey(saved);
    } else {
      key = await VaultKey.unlock(saved, password);
    }
    if (space == null || space != _state.space) {
      throw const VaultException(VaultFailure.failed);
    }
    _key = key;
    _reset();
    await _state.forgetRemoved();
    await _save();
    notifyListeners();
    await sync();
  }

  Future<void> turnOff() async {
    _soon?.cancel();
    _key = null;
    await _save();
    notifyListeners();
  }

  Future<void> erase() async {
    await _api.erase();
    await turnOff();
    await loadInfo();
  }

  Future<void> eraseWith(String token) async {
    _key = null;
    for (var attempt = 1; attempt <= _eraseAttempts; attempt++) {
      try {
        return await _api.erase(token: token);
      } on VaultException catch (error) {
        debugPrint('Backup was not deleted: ${error.reason}');
        await Future<void>.delayed(Duration(seconds: attempt));
      }
    }
  }

  Future<void> sync() => _running ??= _sync().whenComplete(() {
    _running = null;
    if (_again) {
      _again = false;
      _onChange();
    }
  });

  Future<void> _sync() async {
    final key = _key;
    if (key == null || !isOn) return;
    _again = false;
    working = true;
    failure = null;
    notifyListeners();
    try {
      await _checkKey(key);
      await _pull(key);
      await _download(key);
      await _pushRemoved(key);
      await _push(key);
      info = await _while(key, _api.info());
      lastBackup = DateTime.now();
      await _save();
    } on _Stopped {
      failure = null;
    } on VaultException catch (error) {
      if (_key == key) {
        if (error.reason == VaultFailure.replaced) await turnOff();
        if (error.reason == VaultFailure.full) await loadInfo();
        failure = error.reason;
      }
    } catch (error) {
      debugPrint('Backup failed: ${error.runtimeType}');
      if (_key == key) failure = VaultFailure.failed;
    }
    working = false;
    notifyListeners();
  }

  Future<void> _checkKey(VaultKey key) async {
    info = await _while(key, _api.info());
    if (info?.key?['id'] != key.id) {
      throw const VaultException(VaultFailure.replaced);
    }
  }

  static String _hash(Map<String, dynamic> record) =>
      base64.encode(sha256.convert(utf8.encode(jsonEncode(record))).bytes);

  static Map<String, String> _hashes(
    Map<String, Map<String, dynamic>> records,
  ) => records.map((id, record) => MapEntry(id, _hash(record)));

  Future<void> _pull(VaultKey key) async {
    final local = _state.exportRecords();
    final lost = _seen.keys
        .where((id) => !local.containsKey(id) && !_state.removed.contains(id))
        .toList();
    if (lost.isNotEmpty) {
      lost.forEach(_seen.remove);
      _cursor = 0;
    }
    while (true) {
      final page = await _while(key, _api.changes(key.id, _cursor));
      final arrived = <String, Map<String, dynamic>?>{};
      for (final (:id, :data) in page.records) {
        arrived[id] = data == null
            ? null
            : jsonDecode(
                utf8.decode(
                  await _while(key, key.open(id, base64.decode(data))),
                ),
              ) as Map<String, dynamic>;
      }
      _merge(arrived);
      _cursor = page.rev;
      await _save();
      if (!page.more) return;
    }
  }

  void _merge(Map<String, Map<String, dynamic>?> arrived) {
    final local = _state.exportRecords();
    final accepted = <String, Map<String, dynamic>?>{};
    final combined = <String>{};
    for (final MapEntry(key: id, value: remote) in arrived.entries) {
      if (_state.removed.contains(id)) continue;
      final mine = local[id];
      final edited = mine != null && _hash(mine) != _seen[id];
      if (remote == null) {
        if (!edited && mine != null) accepted[id] = null;
        _seen.remove(id);
      } else if (!edited) {
        accepted[id] = remote;
      } else if (id == AppState.categoriesRecord && !_seen.containsKey(id)) {
        accepted[id] = {
          for (final MapEntry(:key, :value) in remote.entries)
            key: {...?mine[key] as List?, ...value as List}.toList(),
        };
        combined.add(id);
      } else {
        _seen[id] = '';
      }
    }
    if (accepted.isEmpty) return;
    _state.applyRecords(accepted);
    final applied = _state.exportRecords();
    for (final id in accepted.keys) {
      final record = applied[id];
      if (record != null) {
        _seen[id] = combined.contains(id) ? '' : _hash(record);
      }
    }
  }

  File? _file(String name) {
    final folder = _state.mediaFolder;
    return folder == null ? null : File('${folder.path}/$name');
  }

  Future<void> _pushRemoved(VaultKey key) async {
    final removed = {..._state.removed};
    final gone = removed.where((id) => !id.startsWith('file:')).toList();
    for (var i = 0; i < gone.length; i += 100) {
      final part = gone.sublist(i, math.min(i + 100, gone.length));
      await _while(
        key,
        _api.save(key.id, [for (final id in part) (id: id, data: null)]),
      );
      part.forEach(_seen.remove);
    }
    for (final id in removed.where((id) => id.startsWith('file:'))) {
      final name = id.substring(5);
      await _while(key, _api.removeFile(key.id, name));
      await _while(key, _api.removeFile(key.id, '$name.parts'));
      _stored.remove(name);
    }
    if (removed.isNotEmpty) await _state.forgetRemoved(removed);
  }

  Future<void> _push(VaultKey key) async {
    final local = _state.exportRecords();
    for (final name in _state.mediaNames) {
      final file = _file(name);
      if (_stored.contains(name) || file == null || !file.existsSync()) {
        continue;
      }
      if (await file.length() > _maxFileBytes) continue;
      await _while(key, _upload(key, name, await file.readAsBytes()));
      _stored.add(name);
      await _save();
    }

    final current = await _while(key, compute(_hashes, local));
    final changed = {
      for (final MapEntry(key: id, value: hash) in current.entries)
        if (hash != _seen[id]) id: (local[id]!, hash),
    };
    var batch = <VaultRecord>[];
    var hashes = <String, String>{};
    var size = 0;
    Future<void> flush() async {
      if (batch.isEmpty) return;
      await _while(key, _api.save(key.id, batch));
      _seen.addAll(hashes);
      await _save();
      batch = [];
      hashes = {};
      size = 0;
    }

    for (final MapEntry(key: id, value: (record, hash)) in changed.entries) {
      final data = base64.encode(
        await _while(key, key.seal(id, utf8.encode(jsonEncode(record)))),
      );
      if (size + data.length > _batchBytes || batch.length == 100) {
        await flush();
      }
      batch.add((id: id, data: data));
      hashes[id] = hash;
      size += data.length;
    }
    await flush();
  }

  Future<void> _upload(VaultKey key, String name, Uint8List bytes) async {
    final parts = (bytes.length / _partSize).ceil();
    for (var part = parts - 1; part >= 0; part--) {
      final chunk = bytes.sublist(
        part * _partSize,
        math.min((part + 1) * _partSize, bytes.length),
      );
      await _api.savePart(
        key.id,
        name,
        part,
        await key.seal('$name/$part/$parts', chunk),
      );
    }
    if (parts > 0) {
      await _api.savePart(
        key.id,
        '$name.parts',
        0,
        await key.seal('$name.parts', utf8.encode('$parts')),
      );
    }
  }

  Future<void> _download(VaultKey key) async {
    var arrived = false;
    for (final name in _state.mediaNames) {
      final file = _file(name);
      if (file == null || file.existsSync()) continue;
      final count = await _while(key, _api.readPart(key.id, '$name.parts', 0));
      if (count == null) continue;
      final parts = int.parse(
        utf8.decode(await key.open('$name.parts', count)),
      );
      final bytes = BytesBuilder(copy: false);
      for (var part = 0; part < parts; part++) {
        final data = await _while(key, _api.readPart(key.id, name, part));
        if (data == null) break;
        bytes.add(await key.open('$name/$part/$parts', data));
        if (part == parts - 1) {
          final partial = File('${file.path}.part');
          await partial.create(recursive: true);
          await partial.writeAsBytes(bytes.takeBytes(), flush: true);
          await partial.rename(file.path);
          _stored.add(name);
          arrived = true;
        }
      }
    }
    if (arrived) _state.mediaArrived();
  }
}
