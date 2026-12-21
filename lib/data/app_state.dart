import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/theme.dart';
import '../services/ai/ai_engine.dart';
import '../services/auth_service.dart';
import '../services/document_facts.dart';
import '../services/sync/sync_service.dart';
import 'models.dart';

class AppState extends ChangeNotifier {
  static const _kItems = 'alu_items';
  static const _kTasks = 'alu_tasks';
  static const _kReminders = 'alu_reminders';
  static const _kMessages = 'alu_messages';
  static const _kMigrated = 'alu_migrated_v2';
  static const _kName = 'alu_name';
  static const _kAvatar = 'alu_avatar';
  static const _kNotifAsked = 'alu_notif_asked';
  static const _kTheme = 'alu_theme';
  static const _kLang = 'alu_lang';
  static const _kCustomCats = 'alu_custom_cats';
  static const _kHiddenCats = 'alu_hidden_cats';
  static const _kLibraryGrid = 'alu_library_grid';
  static const _kRemoved = 'alu_removed';
  static const _kFactsRead = 'alu_facts_read';
  static const categoriesRecord = 'meta:categories';

  static const maxTitleLength = 200;
  static const maxBodyLength = 20000;
  static const maxTextLength = 100000;
  static const maxCategoryLength = 40;

  List<LifeItem> items = [];
  List<Task> tasks = [];
  List<Reminder> reminders = [];
  List<ChatMessage> messages = [];
  List<String> customCategories = [];
  List<String> hiddenCategories = [];

  static const guestName = 'Guest';

  final AuthService? auth;
  final AiEngine? ai;

  final Directory? mediaFolder;
  SyncService? sync;
  Set<String> removed = {};

  AppState({this.auth, this.ai, this.mediaFolder});

  String userName = guestName;
  String? avatarPath;
  bool notifPermAsked = false;
  String themeKey = AppColors.defaultTheme;
  String langCode = 'en';
  bool libraryGrid = true;

  static String _sanitize(String raw, int maxLen) {
    var s = raw.trim().replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');
    if (s.length > maxLen) s = s.substring(0, maxLen);
    return s;
  }

  static String _sanitizeCategory(String raw) =>
      _sanitize(raw, maxCategoryLength).replaceAll('|', '/');

  late SharedPreferences _prefs;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();

    items = _decode(_kItems, LifeItem.fromJson);
    tasks = _decode(_kTasks, Task.fromJson);
    reminders = _decode(_kReminders, Reminder.fromJson);
    messages = _decode(_kMessages, ChatMessage.fromJson);

    if (!(_prefs.getBool(_kMigrated) ?? false)) {
      const sampleItems = {'s1', 's2', 'd1', 'r1', 't1', 'n1', 'n2'};
      const sampleTasks = {'tk1', 'tk2', 'tk3', 'tk4'};
      items.removeWhere((i) => sampleItems.contains(i.id));
      tasks.removeWhere((t) => sampleTasks.contains(t.id));
      reminders.removeWhere((r) => r.id == 'rm1');
      messages.clear();
      await _saveAll();
      await _prefs.setBool(_kMigrated, true);
    }

    userName = _sanitize(_prefs.getString(_kName) ?? guestName, maxTitleLength);
    avatarPath = _prefs.getString(_kAvatar);
    notifPermAsked = _prefs.getBool(_kNotifAsked) ?? false;
    _readTheme(_prefs);
    langCode = _prefs.getString(_kLang) ?? 'en';
    customCategories = (_prefs.getString(_kCustomCats) ?? '')
        .split('|')
        .where((s) => s.trim().isNotEmpty)
        .toList();
    hiddenCategories = (_prefs.getString(_kHiddenCats) ?? '')
        .split('|')
        .where((s) => s.trim().isNotEmpty)
        .toList();
    libraryGrid = _prefs.getBool(_kLibraryGrid) ?? true;
    removed = (_prefs.getStringList(_kRemoved) ?? []).toSet();
    if (!(_prefs.getBool(_kFactsRead) ?? false)) {
      for (final item in items) {
        if (item.type != ItemType.note) readFacts(item);
      }
      await _saveAll();
      await _prefs.setBool(_kFactsRead, true);
    }
    auth?.addListener(_onAccountChanged);
    _onAccountChanged();
  }

  List<T> _decode<T>(String key, T Function(Map<String, dynamic>) f) {
    final raw = _prefs.getString(key);
    if (raw == null) return [];
    try {
      final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
      return list.map(f).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _saveAll() async {
    String enc(List<dynamic> l) =>
        jsonEncode(l.map((e) => e.toJson()).toList());
    await _prefs.setString(_kItems, enc(items));
    await _prefs.setString(_kTasks, enc(tasks));
    await _prefs.setString(_kReminders, enc(reminders));
    await _prefs.setString(_kMessages, enc(messages));
  }

  String _id() => DateTime.now().microsecondsSinceEpoch.toString();

  Future<String> persistFile(String source, String type) async {
    final folder = mediaFolder;
    if (folder == null) return source;
    await folder.create(recursive: true);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    return (await File(source).copy('${folder.path}/$stamp.$type')).path;
  }

  String? _mediaName(String? path) {
    if (path == null) return null;
    final file = File(path);
    return file.parent.path == mediaFolder?.path
        ? file.uri.pathSegments.last
        : null;
  }

  String? _mediaPath(Object? name) =>
      name is String && mediaFolder != null && !name.contains(RegExp(r'[/\\]'))
      ? '${mediaFolder!.path}/$name'
      : null;

  void discardFiles(Iterable<String?> paths) {
    for (final path in paths.nonNulls) {
      if (_mediaName(path) != null) _deleteFile(path);
    }
  }

  Future<void> _deleteFile(String path) async {
    try {
      await File(path).delete();
    } on FileSystemException catch (error) {
      debugPrint('File was not deleted: ${error.message}');
    }
  }

  void _forget(String record) {
    removed.add(record);
    _prefs.setStringList(_kRemoved, removed.toList());
  }

  Future<void> forgetRemoved([Set<String>? sent]) async {
    removed = sent == null ? {} : removed.difference(sent);
    await _prefs.setStringList(_kRemoved, removed.toList());
  }

  Set<String> get mediaNames => {
    for (final item in items) ...[
      ?_mediaName(item.imagePath),
      ?_mediaName(item.filePath),
    ],
  };

  void mediaArrived() => notifyListeners();

  Map<String, Map<String, dynamic>> exportRecords() => {
    for (final item in items)
      'item:${item.id}': {
        ...item.toJson(),
        'imagePath': _mediaName(item.imagePath),
        'filePath': _mediaName(item.filePath),
      },
    for (final task in tasks) 'task:${task.id}': task.toJson(),
    for (final reminder in reminders)
      'reminder:${reminder.id}': reminder.toJson(),
    categoriesRecord: {'custom': customCategories, 'hidden': hiddenCategories},
  };

  void applyRecords(Map<String, Map<String, dynamic>?> records) {
    void put<T>(List<T> list, bool Function(T) same, T? value) {
      final index = list.indexWhere(same);
      if (index >= 0) list.removeAt(index);
      if (value != null) list.insert(index < 0 ? list.length : index, value);
    }

    for (final MapEntry(:key, value: record) in records.entries) {
      final id = key.substring(key.indexOf(':') + 1);
      if (key == categoriesRecord && record != null) {
        customCategories = (record['custom'] as List).cast<String>().toList();
        hiddenCategories = (record['hidden'] as List).cast<String>().toList();
      } else if (key.startsWith('item:')) {
        put(
          items,
          (item) => item.id == id,
          record == null
              ? null
              : LifeItem.fromJson({
                  ...record,
                  'imagePath': _mediaPath(record['imagePath']),
                  'filePath': _mediaPath(record['filePath']),
                }),
        );
      } else if (key.startsWith('task:')) {
        put(
          tasks,
          (task) => task.id == id,
          record == null ? null : Task.fromJson(record),
        );
      } else if (key.startsWith('reminder:')) {
        put(
          reminders,
          (reminder) => reminder.id == id,
          record == null ? null : Reminder.fromJson(record),
        );
      }
    }
    _prefs.setString(_kCustomCats, customCategories.join('|'));
    _prefs.setString(_kHiddenCats, hiddenCategories.join('|'));
    _saveAll();
    notifyListeners();
  }

  List<LifeItem> get spending =>
      items.where((item) => item.amount != null).toList()..sort(
        (a, b) =>
            (b.spentOn ?? b.createdAt).compareTo(a.spentOn ?? a.createdAt),
      );

  List<LifeItem> itemsOfType(ItemType t) {
    final l = items.where((i) => i.type == t).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return l;
  }

  List<LifeItem> get recentItems {
    final l = [...items]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return l;
  }

  int countType(ItemType t) => items.where((i) => i.type == t).length;

  void addItem(LifeItem item) {
    items.add(item);
    _saveAll();
    notifyListeners();
  }

  void updateItem(LifeItem item) {
    _saveAll();
    notifyListeners();
  }

  static void readFacts(LifeItem item) {
    final region = PlatformDispatcher.instance.locale.countryCode;
    final facts = DocumentFacts.read(item.content, monthFirst: region == 'US');
    item
      ..due ??= facts.due
      ..amount ??= facts.amount
      ..currency ??= facts.currency
      ..spentOn ??= facts.amount == null ? null : facts.date;
  }

  void toggleImportant(LifeItem item) {
    item.important = !item.important;
    _saveAll();
    notifyListeners();
  }

  void deleteItem(String id) {
    for (final item in items.where((item) => item.id == id)) {
      for (final path in [item.imagePath, item.filePath].nonNulls) {
        final name = _mediaName(path);
        if (name == null) continue;
        removed.add('file:$name');
        _deleteFile(path);
      }
    }
    items.removeWhere((i) => i.id == id);
    reminders.removeWhere((reminder) {
      if (reminder.itemId != id) return false;
      removed.add('reminder:${reminder.id}');
      return true;
    });
    _forget('item:$id');
    _saveAll();
    notifyListeners();
  }

  void addCustomCategory(String name) {
    final n = _sanitizeCategory(name);
    if (n.isEmpty ||
        customCategories.contains(n) ||
        items.any((i) => i.category == n)) {
      return;
    }
    customCategories.add(n);
    _prefs.setString(_kCustomCats, customCategories.join('|'));
    notifyListeners();
  }

  bool isCategoryHidden(String key) => hiddenCategories.contains(key);

  Future<void> hideCategory(String key) async {
    if (!hiddenCategories.contains(key)) hiddenCategories.add(key);
    await _prefs.setString(_kHiddenCats, hiddenCategories.join('|'));
    notifyListeners();
  }

  Future<void> unhideCategory(String key) async {
    hiddenCategories.remove(key);
    await _prefs.setString(_kHiddenCats, hiddenCategories.join('|'));
    notifyListeners();
  }

  void removeCustomCategory(String name) {
    customCategories.remove(name);
    _prefs.setString(_kCustomCats, customCategories.join('|'));
    notifyListeners();
  }

  List<LifeItem> itemsInCategory(String name) => [
    for (final item in recentItems)
      if (item.category == name) item,
  ];

  List<LifeItem> searchItems(String query) {
    if (query.trim().isEmpty) return [];
    final l = items.where((i) => i.matches(query)).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return l;
  }

  LifeItem createNote(String title, String body) {
    final safeTitle = _sanitize(title, maxTitleLength);
    final safeBody = _sanitize(body, maxBodyLength);
    final n = LifeItem(
      id: _id(),
      type: ItemType.note,
      title: safeTitle.isEmpty ? 'Untitled note' : safeTitle,
      category: 'Personal',
      content: safeBody,
      createdAt: DateTime.now(),
    );
    addItem(n);
    return n;
  }

  List<Task> get openTasks => tasks.where((t) => !t.done).toList()
    ..sort(
      (a, b) => (a.dueTime ?? a.createdAt).compareTo(b.dueTime ?? b.createdAt),
    );

  List<Task> get doneTasks => tasks.where((t) => t.done).toList();

  void addTask(
    String title, {
    TaskPriority priority = TaskPriority.normal,
    DateTime? due,
  }) {
    tasks.add(
      Task(
        id: _id(),
        title: _sanitize(title, maxTitleLength),
        priority: priority,
        dueTime: due,
        createdAt: DateTime.now(),
      ),
    );
    _saveAll();
    notifyListeners();
  }

  void toggleTask(Task t) {
    t.done = !t.done;
    _saveAll();
    notifyListeners();
  }

  void deleteTask(String id) {
    tasks.removeWhere((t) => t.id == id);
    _forget('task:$id');
    _saveAll();
    notifyListeners();
  }

  List<Reminder> get upcomingReminders {
    final now = DateTime.now();
    final times = {
      for (final reminder in reminders) reminder: ?reminder.next(now),
    };
    return times.keys.toList()..sort((a, b) => times[a]!.compareTo(times[b]!));
  }

  List<Reminder> get pastReminders {
    final now = DateTime.now();
    return reminders.where((reminder) => reminder.next(now) == null).toList()
      ..sort((a, b) => b.when.compareTo(a.when));
  }

  void addReminder(
    String title,
    DateTime when, {
    RepeatMode repeat = RepeatMode.never,
    String? itemId,
  }) {
    reminders.add(
      Reminder(
        id: _id(),
        title: _sanitize(title, maxTitleLength),
        when: when,
        repeat: repeat,
        itemId: itemId,
        createdAt: DateTime.now(),
      ),
    );
    _saveAll();
    notifyListeners();
  }

  void deleteReminder(String id) {
    reminders.removeWhere((r) => r.id == id);
    _forget('reminder:$id');
    _saveAll();
    notifyListeners();
  }

  void addMessage(ChatMessage m) {
    messages.add(m);
    _saveAll();
    notifyListeners();
  }

  void clearChat() {
    messages.clear();
    _saveAll();
    notifyListeners();
  }

  Future<void> updateProfile({String? name, String? avatar}) async {
    if (name != null && name.trim().isNotEmpty) {
      userName = _sanitize(name, maxTitleLength);
    }
    if (avatar != null) avatarPath = avatar.isEmpty ? null : avatar;
    await _prefs.setString(_kName, userName);
    if (avatarPath == null) {
      await _prefs.remove(_kAvatar);
    } else {
      await _prefs.setString(_kAvatar, avatarPath!);
    }
    notifyListeners();
  }

  Account? get account => auth?.account;

  bool get needsSignIn => auth != null && account == null;

  void _onAccountChanged() {
    final name = _sanitize(account?.name ?? '', maxTitleLength);
    if (userName == guestName && name.isNotEmpty) {
      userName = name;
      _prefs.setString(_kName, name);
    }
    notifyListeners();
  }

  Future<void> signOut() => auth!.signOut();

  Future<void> deleteAccount() async {
    final erase = sync?.eraser(await auth!.idToken());
    await auth!.deleteAccount();
    await erase?.call();
  }

  Future<void> markNotifPermAsked() async {
    notifPermAsked = true;
    await _prefs.setBool(_kNotifAsked, true);
    notifyListeners();
  }

  void _readTheme(SharedPreferences preferences) {
    final saved = preferences.getString(_kTheme);
    themeKey = palettes.containsKey(saved) ? saved! : AppColors.defaultTheme;
  }

  Future<void> loadTheme() async {
    _readTheme(await SharedPreferences.getInstance());
  }

  Future<void> setTheme(String key) async {
    themeKey = key;
    await _prefs.setString(_kTheme, key);
    notifyListeners();
  }

  Future<void> setLibraryGrid(bool grid) async {
    libraryGrid = grid;
    notifyListeners();
    await _prefs.setBool(_kLibraryGrid, grid);
  }

  Future<void> setLang(String code) async {
    langCode = code;
    await _prefs.setString(_kLang, code);
    notifyListeners();
  }
}
