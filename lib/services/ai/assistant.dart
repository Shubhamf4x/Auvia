import '../../core/fmt.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import 'ai_engine.dart';

class ScanAnalysis {
  final String title;
  final String category;
  final String extractedText;
  final List<String> keyInfo;
  final DateTime? due;

  const ScanAnalysis({
    required this.title,
    required this.category,
    required this.extractedText,
    required this.keyInfo,
    this.due,
  });
}

class AiReply {
  final String text;
  final ({String title, DateTime when})? reminder;
  final String? task;

  const AiReply(this.text, {this.reminder, this.task});
}

enum DocumentAction { summarize, explain, extract }

class Assistant {
  final AppState state;

  const Assistant(this.state);

  static const _categories = [
    'Travel',
    'Bills',
    'Shopping',
    'Entertainment',
    'Career',
    'Personal',
    'Work',
  ];

  static final _remind = RegExp(
    r'^(?:please\s+)?(?:remind me (?:to|about)|(?:set|create|add) (?:a |an )?reminder(?: to| for)?)\s+(.+)$',
    caseSensitive: false,
  );
  static final _addTask = RegExp(
    r'^(?:please\s+)?(?:add|create) (?:a |an )?task(?: to)?[:\s]\s*(.+)$',
    caseSensitive: false,
  );

  Future<AiReply> chat(
    String input, {
    void Function(String text)? onText,
  }) async {
    final message = input.trim();
    final remind = _remind.firstMatch(message);
    if (remind != null) {
      final reminder = parseReminder(remind.group(1)!);
      return AiReply(
        'Done. I set a reminder:\n\n"${reminder.title}"\n'
        '${Fmt.weekdayName(reminder.when)}, '
        '${Fmt.dayMonthYear(reminder.when)} at ${Fmt.time12(reminder.when)}',
        reminder: reminder,
      );
    }
    final task = _addTask.firstMatch(message);
    if (task != null) {
      final title = _capitalized(task.group(1)!);
      return AiReply('Done. I added "$title" to your tasks.', task: title);
    }

    final engine = _engine;
    final history = _history(message);
    return AiReply(
      await engine.answer(
        AiRequest(
          instructions: _instructions(message, history, engine.promptBudget),
          turns: [...history, (fromUser: true, text: message)],
        ),
        onText: onText,
      ),
    );
  }

  LifeItem? get newestDocument {
    final readable = [
      for (final item in state.items)
        if (item.content.trim().isNotEmpty) item,
    ];
    if (readable.isEmpty) return null;
    return readable.reduce((a, b) => a.createdAt.isAfter(b.createdAt) ? a : b);
  }

  Future<String> document(
    LifeItem item,
    DocumentAction action, {
    void Function(String text)? onText,
  }) {
    final engine = _engine;
    final task = switch (action) {
      DocumentAction.summarize =>
        'Summarize this document in two or three short sentences.',
      DocumentAction.explain =>
        'Explain in simple words what this document is, what it means for '
            'the reader and what they may need to do.',
      DocumentAction.extract =>
        'List the important facts in this document, such as names, amounts, '
            'dates and reference numbers. One short bullet per fact.',
    };
    return engine.answer(
      AiRequest(
        instructions:
            'You help people understand their documents. Use only what the '
            'document says. Never add places, names or facts that are not in '
            'it. Write plain text without '
            'Markdown.',
        turns: [
          (
            fromUser: true,
            text:
                '$task Write in ${_languageName()}.\n\n'
                'Document "${item.title}":\n'
                '${_fit(item.content, engine.promptBudget)}',
          ),
        ],
      ),
      onText: onText,
    );
  }

  Future<ScanAnalysis> analyze(String text) async {
    if (text.isEmpty) {
      return const ScanAnalysis(
        title: 'Photo',
        category: 'Personal',
        extractedText: '',
        keyInfo: [],
      );
    }
    final engine = state.ai;
    if (engine != null) {
      try {
        final reply = await engine.answer(
          AiRequest(
            instructions:
                'You file documents. Use only what the text says and never '
                'invent details.',
            turns: [
              (fromUser: true, text: _scanPrompt(_exampleText)),
              (fromUser: false, text: _exampleReply),
              (
                fromUser: true,
                text: _scanPrompt(_fit(text, engine.promptBudget)),
              ),
            ],
          ),
        );
        final analysis = _parseAnalysis(reply, text);
        if (analysis != null) return analysis;
      } on AiException {
        return _basicAnalysis(text);
      }
    }
    return _basicAnalysis(text);
  }

  static const _exampleText =
      'AquaFlow Water Company\nCustomer: J. Doe\nMeter 118\n'
      'Amount payable: 640.00\nPay by: 9 May 2025';
  static const _exampleReply =
      'Title: AquaFlow water bill\nCategory: Bills\nDue: 2025-05-09\n'
      'Fact: Amount payable 640.00\nFact: Pay by 9 May 2025\n'
      'Fact: Customer J. Doe';

  static String _scanPrompt(String text) =>
      'Give this document a short title, one category '
      '(${_categories.join(', ')}) and its three most important facts. If '
      'something must be paid, renewed or done by a date, add that date as '
      '"Due: YYYY-MM-DD".\n\n'
      'Document:\n$text';

  AiEngine get _engine =>
      state.ai ?? (throw const AiException(AiFailure.failed));

  String _languageName() => _languages[state.langCode] ?? 'English';

  static const _languages = {
    'en': 'English',
    'es': 'Spanish',
    'fr': 'French',
    'de': 'German',
    'pt': 'Portuguese',
    'it': 'Italian',
    'nl': 'Dutch',
    'ru': 'Russian',
    'tr': 'Turkish',
    'ar': 'Arabic',
    'ur': 'Urdu',
    'hi': 'Hindi',
    'bn': 'Bengali',
    'ta': 'Tamil',
    'zh': 'Chinese',
    'ja': 'Japanese',
    'ko': 'Korean',
    'vi': 'Vietnamese',
    'th': 'Thai',
    'id': 'Indonesian',
  };

  List<AiTurn> _history(String message) {
    final turns = [
      for (final m in state.messages) (fromUser: m.fromUser, text: m.text),
    ];
    if (turns.isNotEmpty &&
        turns.last.fromUser &&
        turns.last.text.trim() == message) {
      turns.removeLast();
    }
    final recent = turns.length > 8 ? turns.sublist(turns.length - 8) : turns;
    return [
      for (final turn in recent.skipWhile((turn) => !turn.fromUser))
        (fromUser: turn.fromUser, text: _fit(turn.text, 600)),
    ];
  }

  String _instructions(String message, List<AiTurn> history, int budget) {
    final asked = [
      for (final turn in history)
        if (turn.fromUser) turn.text,
      message,
    ].join(' ');
    final now = DateTime.now();
    final tasks = state.openTasks
        .take(10)
        .map(
          (task) =>
              '- ${task.title}'
              '${task.dueTime == null ? '' : ', due ${Fmt.dayMonthYear(task.dueTime!)}'}',
        );
    final reminders = state.upcomingReminders
        .take(10)
        .map((r) => '- ${r.title}, ${Fmt.dayMonthYear(r.when)}');
    final fixed = [
      'You are Auvia, an assistant for the user\'s documents. Answer from the '
          'documents below and name the document you used. If the answer is '
          'not in them, say you could not find it. Never invent details. '
          'Give exact dates and amounts. Be brief, write plain text without '
          'Markdown, put each entry of a list on its own line starting with '
          '"- ", and reply in the language of the user\'s last message.',
      'To judge what is soon or overdue, the current date is '
          '${Fmt.dayMonthYear(now)}. Take every other date from the documents.',
      if (tasks.isNotEmpty) 'Open tasks:\n${tasks.join('\n')}',
      if (reminders.isNotEmpty) 'Reminders:\n${reminders.join('\n')}',
    ].join('\n\n');
    return '$fixed\n\nDocuments:\n'
        '${documentContext(state.items, asked, budget - estimateTokens(fixed))}';
  }

  static String documentContext(
    List<LifeItem> items,
    String question,
    int budget,
  ) {
    if (items.isEmpty) return '(none saved yet)';
    final words = _words(question);
    final ranked =
        [
          for (final item in items)
            (
              item: item,
              score:
                  3 * _hits('${item.title} ${item.category}', words) +
                  _hits(item.content, words),
            ),
        ]..sort((a, b) {
          final byScore = b.score.compareTo(a.score);
          return byScore != 0
              ? byScore
              : b.item.createdAt.compareTo(a.item.createdAt);
        });

    final best = ranked.first.score;
    final relevant = best < 3
        ? ranked
        : ranked.where((entry) => entry.score * 2 >= best);

    final parts = <String>[];
    var left = budget;
    for (final (index, entry) in relevant.indexed) {
      final item = entry.item;
      final heading =
          '[${item.title}] ${item.type.label}, ${item.category}, '
          'added ${Fmt.dayMonthYear(item.createdAt)}';
      left -= estimateTokens(heading);
      if (left < 0) break;
      final content = index < 4 && left > 60
          ? _passages(
              item.content,
              words,
              index == 0 ? left * 2 ~/ 3 : left ~/ 2,
            )
          : '';
      left -= content.isEmpty ? 0 : estimateTokens(content);
      parts.add(content.isEmpty ? heading : '$heading\n$content');
    }
    return parts.join('\n\n');
  }

  static final _fillers =
      'about and any are can could did does document documents file files find '
              'for from get give has have how into latest many mine much need '
              'new recent recently show soon tell that the their them there '
              'these this was were what when where which who why will with you '
              'your'
          .split(' ')
          .toSet();

  static Set<String> _words(String text) => text
      .toLowerCase()
      .split(RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true))
      .where(
        (word) =>
            !_fillers.contains(word) &&
            (word.length > 2 || word.codeUnits.any((c) => c > 0x2E7F)),
      )
      .toSet();

  static int _hits(String text, Set<String> words) {
    final lower = text.toLowerCase();
    return words.where(lower.contains).length;
  }

  static String _passages(String content, Set<String> words, int budget) {
    final text = content.trim();
    if (estimateTokens(text) <= budget) return text;
    const size = 400;
    final chunks = [
      for (var at = 0; at < text.length; at += size)
        text.substring(at, at + size > text.length ? text.length : at + size),
    ];
    final best = [for (var i = 0; i < chunks.length; i++) i]
      ..sort((a, b) {
        final byHits = _hits(
          chunks[b],
          words,
        ).compareTo(_hits(chunks[a], words));
        return byHits != 0 ? byHits : a.compareTo(b);
      });
    final chosen = <int>[];
    var left = budget;
    for (final index in best) {
      final cost = estimateTokens(chunks[index]);
      if (cost > left) break;
      left -= cost;
      chosen.add(index);
    }
    if (chosen.isEmpty) return _fit(text, budget);
    chosen.sort();
    return chosen.map((index) => chunks[index]).join(' … ');
  }

  static String _fit(String text, int budget) {
    if (estimateTokens(text) <= budget) return text;
    var low = 0, high = text.length;
    while (low < high) {
      final middle = (low + high + 1) ~/ 2;
      if (estimateTokens(text.substring(0, middle)) <= budget) {
        low = middle;
      } else {
        high = middle - 1;
      }
    }
    return text.substring(0, low);
  }

  static final _field = RegExp(
    r'^[\s*-]*(title|category|fact|due)[\s*]*:[\s*]*(.+?)[\s*]*$',
    caseSensitive: false,
    multiLine: true,
  );

  static ScanAnalysis? _parseAnalysis(String reply, String text) {
    final fields = [
      for (final match in _field.allMatches(reply))
        (name: match[1]!.toLowerCase(), value: match[2]!),
    ];
    Iterable<String> values(String name) =>
        fields.where((field) => field.name == name).map((field) => field.value);

    final title = values('title').firstOrNull;
    if (title == null || !_isInText(title, text)) return null;
    final category = values('category').firstOrNull;
    return ScanAnalysis(
      title: _shortTitle(title),
      category:
          _knownCategory(text) ??
          (_categories.contains(category) ? category! : 'Personal'),
      extractedText: text,
      keyInfo: values('fact')
          .where((fact) => _isInText(fact, text))
          .take(4)
          .toList(),
      due: _dueDate(values('due').firstOrNull, text),
    );
  }

  static DateTime? _dueDate(String? value, String text) {
    final date = DateTime.tryParse(value ?? '');
    if (date == null || date.isBefore(DateTime.now())) return null;
    final known = _isInText('${date.day}', text);
    final year =
        _isInText('${date.year}', text) ||
        _isInText('${date.year % 100}', text);
    return known && year ? DateTime(date.year, date.month, date.day) : null;
  }

  static bool _isInText(String fact, String text) {
    Iterable<BigInt> numbers(String source) =>
        RegExp(r'\d+')
            .allMatches(source.replaceAll(RegExp(r'(?<=\d),(?=\d)'), ''))
            .map((match) => BigInt.parse(match[0]!));
    final known = numbers(text).toSet();
    return numbers(fact).every(known.contains);
  }

  static final _amountOrDate = RegExp(
    r'(total|amount|due|date|balance|invoice|[$€£₹¥]\s?\d|\d{1,2}[/.-]\d{1,2}[/.-]\d{2,4})',
    caseSensitive: false,
  );

  static const _signs = {
    'Bills': ['invoice', 'bill', 'amount due', 'total due', 'receipt'],
    'Travel': ['boarding', 'flight', 'ticket', 'passenger', 'hotel', 'train'],
    'Career': ['resume', 'curriculum vitae', 'salary', 'offer letter'],
    'Shopping': ['order', 'delivery', 'qty', 'cart'],
  };

  static String? _knownCategory(String text) {
    final lower = text.toLowerCase();
    for (final MapEntry(:key, :value) in _signs.entries) {
      if (value.any(lower.contains)) return key;
    }
    return null;
  }

  static String _shortTitle(String title) =>
      title.length > 60 ? '${title.substring(0, 60)}…' : title;

  static ScanAnalysis _basicAnalysis(String text) {
    final lines = [
      for (final line in text.split('\n'))
        if (line.trim().isNotEmpty) line.trim(),
    ];
    final title = lines.firstWhere(
      (line) =>
          line.length > 3 && line.contains(RegExp(r'\p{L}', unicode: true)),
      orElse: () => lines.first,
    );
    return ScanAnalysis(
      title: _shortTitle(title),
      category: _knownCategory(text) ?? 'Personal',
      extractedText: text,
      keyInfo: lines.where(_amountOrDate.hasMatch).take(4).toList(),
    );
  }

  static final _time = RegExp(
    r'\bat\s+(\d{1,2})(?::(\d{2}))?\s*(am|pm)?\b',
    caseSensitive: false,
  );
  static final _day = RegExp(
    r'\b(?:on\s+)?(today|tomorrow|monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b',
    caseSensitive: false,
  );
  static const _weekdays = [
    'monday',
    'tuesday',
    'wednesday',
    'thursday',
    'friday',
    'saturday',
    'sunday',
  ];

  static ({String title, DateTime when}) parseReminder(
    String text, {
    DateTime? from,
  }) {
    final now = from ?? DateTime.now();
    final time = _time.firstMatch(text);
    var hour = int.tryParse(time?.group(1) ?? '') ?? 9;
    final minute = int.tryParse(time?.group(2) ?? '') ?? 0;
    final half = time?.group(3)?.toLowerCase();
    if (half == 'pm' && hour < 12) hour += 12;
    if (half == 'am' && hour == 12) hour = 0;

    final day = _day.firstMatch(text)?.group(1)?.toLowerCase();
    final today = DateTime(now.year, now.month, now.day, hour, minute);
    final int ahead;
    if (_weekdays.contains(day)) {
      final days = (_weekdays.indexOf(day!) + 1 - now.weekday) % 7;
      ahead = days == 0 ? 7 : days;
    } else if (day == 'tomorrow') {
      ahead = 1;
    } else {
      ahead = (day == 'today' || time != null) && today.isAfter(now) ? 0 : 1;
    }

    final title = text
        .replaceFirst(_time, '')
        .replaceFirst(_day, '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return (
      title: _capitalized(title.isEmpty ? text : title),
      when: DateTime(now.year, now.month, now.day + ahead, hour, minute),
    );
  }

  static String _capitalized(String text) {
    final trimmed = text.trim();
    return trimmed.isEmpty
        ? trimmed
        : trimmed[0].toUpperCase() + trimmed.substring(1);
  }
}
