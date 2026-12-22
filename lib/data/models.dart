enum ItemType { screenshot, document, note, receipt, ticket }

extension ItemTypeX on ItemType {
  String get label {
    switch (this) {
      case ItemType.screenshot:
        return 'Screenshot';
      case ItemType.document:
        return 'Document';
      case ItemType.note:
        return 'Note';
      case ItemType.receipt:
        return 'Receipt';
      case ItemType.ticket:
        return 'Ticket';
    }
  }
}

DateTime? _time(int? value) =>
    value == null ? null : DateTime.fromMillisecondsSinceEpoch(value);

enum TaskPriority { low, normal, high }

class LifeItem {
  final String id;
  ItemType type;
  String title;
  String category;
  String content;
  String? aiSummary;
  List<String> keyPoints;
  String? imagePath;
  String? filePath;
  DateTime? due;
  double? amount;
  String? currency;
  DateTime? spentOn;
  bool important;
  final DateTime createdAt;

  LifeItem({
    required this.id,
    required this.type,
    required this.title,
    required this.category,
    required this.content,
    this.aiSummary,
    List<String>? keyPoints,
    this.imagePath,
    this.filePath,
    this.due,
    this.amount,
    this.currency,
    this.spentOn,
    this.important = false,
    required this.createdAt,
  }) : keyPoints = keyPoints ?? [];

  bool matches(String query) {
    final q = query.toLowerCase().trim();
    if (q.isEmpty) return false;
    return title.toLowerCase().contains(q) ||
        content.toLowerCase().contains(q) ||
        category.toLowerCase().contains(q) ||
        type.label.toLowerCase().contains(q);
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.index,
        'title': title,
        'category': category,
        'content': content,
        'aiSummary': aiSummary,
        'keyPoints': keyPoints,
        'imagePath': imagePath,
        'filePath': filePath,
        'due': due?.millisecondsSinceEpoch,
        'amount': amount,
        'currency': currency,
        'spentOn': spentOn?.millisecondsSinceEpoch,
        'important': important,
        'createdAt': createdAt.millisecondsSinceEpoch,
      };

  static LifeItem fromJson(Map<String, dynamic> j) => LifeItem(
        id: j['id'],
        type: ItemType.values[j['type']],
        title: j['title'],
        category: j['category'],
        content: j['content'],
        aiSummary: j['aiSummary'],
        keyPoints: (j['keyPoints'] as List?)?.cast<String>() ?? [],
        imagePath: j['imagePath'],
        filePath: j['filePath'],
        due: _time(j['due']),
        amount: (j['amount'] as num?)?.toDouble(),
        currency: j['currency'],
        spentOn: _time(j['spentOn']),
        important: j['important'] ?? false,
        createdAt: DateTime.fromMillisecondsSinceEpoch(j['createdAt']),
      );
}

class Task {
  final String id;
  String title;
  TaskPriority priority;
  DateTime? dueTime;
  bool done;
  final DateTime createdAt;

  Task({
    required this.id,
    required this.title,
    this.priority = TaskPriority.normal,
    this.dueTime,
    this.done = false,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'priority': priority.index,
        'dueTime': dueTime?.millisecondsSinceEpoch,
        'done': done,
        'createdAt': createdAt.millisecondsSinceEpoch,
      };

  static Task fromJson(Map<String, dynamic> j) => Task(
        id: j['id'],
        title: j['title'],
        priority: TaskPriority.values[j['priority'] ?? 1],
        dueTime: _time(j['dueTime']),
        done: j['done'] ?? false,
        createdAt: DateTime.fromMillisecondsSinceEpoch(j['createdAt']),
      );
}

enum RepeatMode { never, daily, weekly, monthly }

class Reminder {
  final String id;
  String title;
  DateTime when;
  RepeatMode repeat;
  final String? itemId;
  final DateTime createdAt;

  Reminder({
    required this.id,
    required this.title,
    required this.when,
    this.repeat = RepeatMode.never,
    this.itemId,
    required this.createdAt,
  });

  DateTime? next([DateTime? from]) {
    final now = from ?? DateTime.now();
    if (when.isAfter(now)) return when;
    if (repeat == RepeatMode.never) return null;
    for (var step = 1; ; step++) {
      final month = DateTime(when.year, when.month + step + 1, 0);
      final time = switch (repeat) {
        RepeatMode.monthly => when.copyWith(
          year: month.year,
          month: month.month,
          day: when.day < month.day ? when.day : month.day,
        ),
        _ => when.copyWith(
          day: when.day + step * (repeat == RepeatMode.weekly ? 7 : 1),
        ),
      };
      if (time.isAfter(now)) return time;
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'when': when.millisecondsSinceEpoch,
        'repeat': repeat.index,
        'itemId': itemId,
        'createdAt': createdAt.millisecondsSinceEpoch,
      };

  static Reminder fromJson(Map<String, dynamic> j) => Reminder(
        id: j['id'],
        title: j['title'],
        when: DateTime.fromMillisecondsSinceEpoch(j['when']),
        repeat: RepeatMode.values[j['repeat'] ?? 0],
        itemId: j['itemId'],
        createdAt: DateTime.fromMillisecondsSinceEpoch(j['createdAt']),
      );
}

enum ChatAction { reminder, task }

class ChatMessage {
  final String id;
  final String text;
  final bool fromUser;
  final DateTime at;
  final ChatAction? action;

  ChatMessage({
    required this.id,
    required this.text,
    required this.fromUser,
    required this.at,
    this.action,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'text': text,
        'fromUser': fromUser,
        'at': at.millisecondsSinceEpoch,
        if (action != null) 'action': action!.name,
      };

  static ChatMessage fromJson(Map<String, dynamic> j) => ChatMessage(
        id: j['id'],
        text: j['text'],
        fromUser: j['fromUser'],
        at: DateTime.fromMillisecondsSinceEpoch(j['at']),
        action: ChatAction.values.asNameMap()[j['action']],
      );
}
