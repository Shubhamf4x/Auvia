import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/theme.dart';
import '../services/account_photo.dart';
import '../services/ai/ai_engine.dart';
import '../services/auth_service.dart';
import '../services/document_facts.dart';
import '../services/plans/plan.dart';
import '../services/plans/plan_service.dart';
import '../services/safe_store.dart';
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
  static const _kAccountPhoto = 'alu_account_photo';
  static const _kNotifAsked = 'alu_notif_asked';
  static const _kPlansSeen = 'alu_plans_seen';
  static const _kTheme = 'alu_theme';
  static const _kLang = 'alu_lang';
  static const _kCustomCats = 'alu_custom_cats';
  static const _kHiddenCats = 'alu_hidden_cats';
  static const _kLibraryGrid = 'alu_library_grid';
  static const _kRemoved = 'alu_removed';
  static const _kFactsRead = 'alu_facts_read';
  static const syncSettings = 'alu_sync';
  static const categoriesRecord = 'meta:categories';
  static const _personal = [
    _kTasks,
    _kReminders,
    _kMessages,
    _kName,
    _kAvatar,
    _kAccountPhoto,
    _kCustomCats,
    _kHiddenCats,
    _kRemoved,
    syncSettings,
    _kItems,
  ];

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

  final FetchPhoto? fetchPhoto;
  final Directory? mediaFolder;
  SyncService? sync;
  PlanService? plans;
  Set<String> removed = {};

  AppState({this.auth, this.ai, this.mediaFolder, this.fetchPhoto});

  String userName = guestName;
  String? avatarPath;
  String? _accountPhoto;
  String? _fetching;
  bool notifPermAsked = false;
  String themeKey = AppColors.defaultTheme;
  String langCode = 'en';
  bool libraryGrid = true;

  static final _mediaFile = RegExp(r'^[\w-]+\.\w+$');

  static String _sanitize(String raw, int maxLen) {
    var s = raw.trim().replaceAll(RegExp(r'[\x00-\x08\x0B\x0C\x0E-\x1F]'), '');
    if (s.length > maxLen) s = s.substring(0, maxLen);
    return s;
  }

  static String _sanitizeCategory(String raw) =>
      _sanitize(raw, maxCategoryLength).replaceAll('|', '/');

  late SharedPreferences _prefs;
  late SafeStore _store;

  String? _space;
  String? _wantedSpace;
  int _openings = 0;
  bool openFailed = false;

  String? get space => _space;
  bool get isOpen => _space != null;

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    _store = SafeStore(_prefs);
    notifPermAsked = _prefs.getBool(_kNotifAsked) ?? false;
    _readTheme(_prefs);
    langCode = _prefs.getString(_kLang) ?? 'en';
    libraryGrid = _prefs.getBool(_kLibraryGrid) ?? true;
    auth?.addListener(_onAccountChanged);
    await openSpace();
  }

  String? get _accountSpace => switch (account) {
    _ when auth == null => '',
    null => null,
    final account => '.${account.id}',
  };

  Future<void> openSpace() async {
    final space = _accountSpace;
    final opening = ++_openings;
    _wantedSpace = space;
    _space = null;
    openFailed = false;
    _fill(const {});
    notifyListeners();
    if (space == null) return;
    final Map<String, String?> saved;
    try {
      if (space.isNotEmpty) await _claim(space);
      saved = {
        for (final key in _personal) key: await _store.read('$key$space'),
      };
    } on PlatformException catch (error) {
      debugPrint('Data could not be opened: ${error.message}');
      if (opening != _openings) return;
      openFailed = true;
      notifyListeners();
      return;
    }
    if (opening != _openings) return;
    _fill(saved);
    _space = space;
    await _upgrade();
    await _keepAvatar();
    _takeAccountName();
    unawaited(_takeAccountPhoto());
    notifyListeners();
  }

  Future<void> _claim(String space) async {
    if (await _store.read('$_kItems$space') != null) return;
    await _move('', space);
  }

  Future<void> _move(String from, String to) async {
    for (final key in _personal) {
      final value = await _store.read('$key$from');
      if (value == null) continue;
      await _store.write('$key$to', value);
      await _store.write('$key$from', null);
    }
  }

  void _fill(Map<String, String?> saved) {
    List<String> names(String key) => (saved[key] ?? '')
        .split('|')
        .where((name) => name.trim().isNotEmpty)
        .toList();
    items = _decode(saved[_kItems], LifeItem.fromJson);
    tasks = _decode(saved[_kTasks], Task.fromJson);
    reminders = _decode(saved[_kReminders], Reminder.fromJson);
    messages = _decode(saved[_kMessages], ChatMessage.fromJson);
    userName = _sanitize(saved[_kName] ?? guestName, maxTitleLength);
    avatarPath = saved[_kAvatar];
    _accountPhoto = saved[_kAccountPhoto];
    customCategories = names(_kCustomCats);
    hiddenCategories = names(_kHiddenCats);
    removed = _list(saved[_kRemoved]).whereType<String>().toSet();
  }

  Future<void> _keepAvatar() async {
    final path = avatarPath;
    if (path == null || mediaFolder == null || _mediaName(path) != null) return;
    if (!File(path).existsSync()) return;
    avatarPath = await persistFile(path, 'jpg');
    await writePersonal(_kAvatar, avatarPath);
  }

  Future<void> _upgrade() async {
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
    if (!(_prefs.getBool(_kFactsRead) ?? false)) {
      for (final item in items) {
        if (item.type != ItemType.note) readFacts(item);
      }
      await _saveAll();
      await _prefs.setBool(_kFactsRead, true);
    }
  }

  static List<dynamic> _list(String? raw) {
    try {
      return raw == null ? [] : jsonDecode(raw) as List;
    } catch (error) {
      debugPrint('Damaged data was skipped: ${error.runtimeType}');
      return [];
    }
  }

  List<T> _decode<T>(String? raw, T Function(Map<String, dynamic>) read) {
    final values = <T>[];
    for (final json in _list(raw)) {
      try {
        values.add(read(json as Map<String, dynamic>));
      } catch (error) {
        debugPrint('A damaged entry was skipped: ${error.runtimeType}');
      }
    }
    return values;
  }

  Future<String?> readPersonal(String key) async =>
      _space == null ? null : _store.read('$key$_space');

  Future<void> writePersonal(String key, String? value) async {
    if (_space case final space?) await _store.write('$key$space', value);
  }

  Future<void> _saveAll() async {
    String text(List<dynamic> list) =>
        jsonEncode([for (final entry in list) entry.toJson()]);
    await Future.wait([
      writePersonal(_kItems, text(items)),
      writePersonal(_kTasks, text(tasks)),
      writePersonal(_kReminders, text(reminders)),
      writePersonal(_kMessages, text(messages)),
    ]);
  }

  Future<void> _saveCategories() => Future.wait([
    writePersonal(_kCustomCats, customCategories.join('|')),
    writePersonal(_kHiddenCats, hiddenCategories.join('|')),
  ]);

  Future<void> _saveRemoved() =>
      writePersonal(_kRemoved, jsonEncode(removed.toList()));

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
      name is String && mediaFolder != null && _mediaFile.hasMatch(name)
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
    _saveRemoved();
  }

  Future<void> forgetRemoved([Set<String>? sent]) async {
    removed = sent == null ? {} : removed.difference(sent);
    await _saveRemoved();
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
      try {
        final id = key.substring(key.indexOf(':') + 1);
        if (key == categoriesRecord && record != null) {
          final custom = List<String>.from(record['custom'] as List);
          final hidden = List<String>.from(record['hidden'] as List);
          customCategories = custom;
          hiddenCategories = hidden;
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
      } catch (error) {
        debugPrint('A damaged record was skipped: ${error.runtimeType}');
      }
    }
    _saveCategories();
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
    _saveCategories();
    notifyListeners();
  }

  bool isCategoryHidden(String key) => hiddenCategories.contains(key);

  Future<void> hideCategory(String key) async {
    if (!hiddenCategories.contains(key)) hiddenCategories.add(key);
    await _saveCategories();
    notifyListeners();
  }

  Future<void> unhideCategory(String key) async {
    hiddenCategories.remove(key);
    await _saveCategories();
    notifyListeners();
  }

  void removeCustomCategory(String name) {
    customCategories.remove(name);
    _saveCategories();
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
    if (avatar != null && avatar != (avatarPath ?? '')) {
      final old = avatarPath;
      avatarPath = avatar.isEmpty ? null : await persistFile(avatar, 'jpg');
      _accountPhoto = null;
      discardFiles([old]);
      await writePersonal(_kAccountPhoto, null);
    }
    await writePersonal(_kName, userName);
    await writePersonal(_kAvatar, avatarPath);
    notifyListeners();
  }

  Account? get account => auth?.account;

  bool get needsSignIn => auth != null && account == null;

  void _onAccountChanged() {
    if (_accountSpace != _wantedSpace) {
      unawaited(openSpace());
      return;
    }
    _takeAccountName();
    unawaited(_takeAccountPhoto());
    notifyListeners();
  }

  void _takeAccountName() {
    final name = _sanitize(account?.name ?? '', maxTitleLength);
    if (!isOpen || userName != guestName || name.isEmpty) return;
    userName = name;
    writePersonal(_kName, name);
  }

  Future<void> _takeAccountPhoto() async {
    final address = account?.photo;
    final folder = mediaFolder;
    final space = _space;
    final old = avatarPath;
    final chosen = old != null && _accountPhoto == null;
    if (address == null || folder == null || fetchPhoto == null) return;
    if (space == null || chosen || address == _accountPhoto) return;
    final fetching = '$space $address';
    if (_fetching == fetching) return;
    _fetching = fetching;
    try {
      final photo = await fetchPhoto!(address);
      if (photo == null || _space != space || avatarPath != old) return;
      await folder.create(recursive: true);
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final file = File('${folder.path}/$stamp.jpg');
      await file.writeAsBytes(photo);
      if (_space != space || avatarPath != old) {
        await _deleteFile(file.path);
        return;
      }
      avatarPath = file.path;
      _accountPhoto = address;
      discardFiles([old]);
      notifyListeners();
      await writePersonal(_kAvatar, avatarPath);
      await writePersonal(_kAccountPhoto, address);
    } on FileSystemException catch (error) {
      debugPrint('Profile picture was not saved: ${error.message}');
    } finally {
      if (_fetching == fetching) _fetching = null;
    }
  }

  Future<void> signOut() async {
    final id = account?.id;
    await auth!.signOut();
    final seen = _prefs.getStringList(_kPlansSeen) ?? const [];
    await _prefs.setStringList(_kPlansSeen, [
      for (final look in seen)
        if (!look.startsWith('$id ')) look,
    ]);
  }

  Future<void> deleteAccount() async {
    final space = _space;
    final token = await auth!.idToken();
    await auth!.deleteAccount();
    if (token != null) {
      await sync?.eraseWith(token);
      await plans?.forget(token);
    }
    if (space == null) return;
    await _store.write('$syncSettings$space', null);
    if (await _store.read(_kItems) == null) await _move(space, '');
  }

  Future<bool> firstLookAtPlans(Plan plan) async {
    final seen = _prefs.getStringList(_kPlansSeen) ?? const [];
    final look = '${account?.id} ${plan.name}';
    if (seen.contains(look)) return false;
    return _prefs.setStringList(_kPlansSeen, [...seen, look]);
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
