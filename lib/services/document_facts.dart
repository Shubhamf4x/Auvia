import 'dart:math' as math;

class DocumentFacts {
  final DateTime? due;
  final double? amount;
  final String? currency;
  final DateTime? date;

  const DocumentFacts({this.due, this.amount, this.currency, this.date});

  static DocumentFacts read(
    String text, {
    DateTime? now,
    bool monthFirst = false,
  }) {
    final today = now ?? DateTime.now();
    final lines = text.split('\n');
    final money = _total(lines);
    return DocumentFacts(
      due: _due(lines, today, monthFirst),
      amount: money?.$1,
      currency: money == null ? null : money.$2 ?? _currencyOf(text),
      date: _latestPast(text, today, monthFirst),
    );
  }

  static const _months = [
    ['jan', 'ene', 'janv', 'gen', 'ocak', 'янв', 'जन'],
    ['feb', 'fév', 'fev', 'şub', 'фев', 'फ़र', 'फर'],
    ['mar', 'mär', 'mrt', 'мар', 'मार्च'],
    ['apr', 'abr', 'avr', 'nis', 'апр', 'अप्रैल'],
    ['may', 'mai', 'mag', 'mei', 'мая', 'май', 'मई'],
    ['jun', 'juin', 'giu', 'haz', 'июн', 'जून'],
    ['jul', 'juil', 'lug', 'tem', 'июл', 'जुलाई'],
    ['aug', 'ago', 'aoû', 'ağu', 'agu', 'авг', 'अग'],
    ['sep', 'set', 'eyl', 'сен', 'सित'],
    ['oct', 'okt', 'out', 'ott', 'eki', 'окт', 'अक्'],
    ['nov', 'kas', 'ноя', 'नव'],
    ['dec', 'dic', 'déc', 'dez', 'des', 'ara', 'дек', 'दिस'],
  ];

  static final _iso = RegExp(
    r'(?<!\d)(\d{4})\s?[-/.年]\s?(\d{1,2})\s?[-/.月]\s?(\d{1,2})(?!\d)',
  );
  static final _numeric = RegExp(
    r'(?<![\d.,])(\d{1,2})\s?([-/.])\s?(\d{1,2})\s?\2\s?(\d{4}|\d{2})(?!\d)',
  );
  static final _dayMonth = RegExp(
    r'(?<!\d)(\d{1,2})(?:st|nd|rd|th|º|\.)?[\s-]+(?:de\s+)?([\p{L}\p{M}]{3,})\.?,?[\s-]+(?:de\s+)?(\d{4}|\d{2})(?!\d)',
    unicode: true,
    caseSensitive: false,
  );
  static final _monthDay = RegExp(
    r'(\p{L}{3,})\.?\s+(\d{1,2})(?:st|nd|rd|th)?,?\s+(\d{4})(?!\d)',
    unicode: true,
    caseSensitive: false,
  );

  static int? _month(String word) {
    final lower = word.toLowerCase();
    final found = [
      for (final (index, names) in _months.indexed)
        for (final name in names)
          if (lower.startsWith(name)) (name.length, index + 1),
    ]..sort((a, b) => b.$1.compareTo(a.$1));
    return found.firstOrNull?.$2;
  }

  static DateTime? _valid(int year, int? month, int day) {
    if (month == null || month < 1 || month > 12 || day < 1) return null;
    final full = year < 100 ? 2000 + year : year;
    if (full < 1990 || full > 2100) return null;
    final date = DateTime(full, month, day);
    return date.day == day ? date : null;
  }

  static List<(int, DateTime)> datesIn(String text, {bool monthFirst = false}) {
    int number(Match match, int group) => int.parse(match[group]!);
    final found = <(int, DateTime)>[];
    void add(Match match, DateTime? date) {
      if (date != null) found.add((match.start, date));
    }

    for (final match in _iso.allMatches(text)) {
      add(match, _valid(number(match, 1), number(match, 2), number(match, 3)));
    }
    for (final match in _numeric.allMatches(text)) {
      final (first, second) = (number(match, 1), number(match, 3));
      final monthIsFirst =
          second > 12 || (monthFirst && first <= 12 && match[2] == '/');
      add(
        match,
        monthIsFirst
            ? _valid(number(match, 4), first, second)
            : _valid(number(match, 4), second, first),
      );
    }
    for (final match in _dayMonth.allMatches(text)) {
      add(match, _valid(number(match, 3), _month(match[2]!), number(match, 1)));
    }
    for (final match in _monthDay.allMatches(text)) {
      add(match, _valid(number(match, 3), _month(match[1]!), number(match, 2)));
    }
    return found..sort((a, b) => a.$1.compareTo(b.$1));
  }

  static final _dueWords = RegExp(
    r"\b(due|pay(?:able)?\s+(?:by|before|on)|pay\s+before|last\s+date|deadline|expir\w*|valid\s+(?:until|till|thru|through|upto|up\s+to)|renew\w*\s+(?:by|on|date)|venc\w+|caduc\w+|fecha\s+l[ií]mite|échéance|à\s+payer\s+avant|date\s+limite|fällig\w*|zahlbar\s+bis|gültig\s+bis|scaden\w+|scade|verval\w+|uiterlijk|jatuh\s+tempo|son\s+ödeme)|срок|оплатить\s+до|देय|अंतिम\s+तिथि|到期|截止|支払期限|お支払期限|有効期限|납부기한|만료|hạn\s+thanh\s+toán|ครบกำหนด|الاستحقاق",
    caseSensitive: false,
    unicode: true,
  );

  static DateTime? _due(List<String> lines, DateTime now, bool monthFirst) {
    final today = DateTime(now.year, now.month, now.day);
    for (final (index, line) in lines.indexed) {
      final word = _dueWords.firstMatch(line);
      if (word == null) continue;
      final next = lines.skip(index + 1).take(2).join('\n');
      final after = '${line.substring(word.start)}\n$next';
      for (final (_, date) in datesIn(after, monthFirst: monthFirst)) {
        if (!date.isBefore(today)) return date;
      }
    }
    return null;
  }

  static DateTime? _latestPast(String text, DateTime now, bool monthFirst) {
    final oldest = DateTime(now.year - 3, now.month, now.day);
    final past = [
      for (final (_, date) in datesIn(text, monthFirst: monthFirst))
        if (!date.isAfter(now) && date.isAfter(oldest)) date,
    ];
    return past.isEmpty ? null : past.reduce((a, b) => a.isAfter(b) ? a : b);
  }

  static const _signs = {
    '₹': '₹',
    'rs': '₹',
    'inr': '₹',
    '€': '€',
    'eur': '€',
    '£': '£',
    'gbp': '£',
    '¥': '¥',
    'jpy': '¥',
    'cny': '¥',
    '₩': '₩',
    'krw': '₩',
    '₫': '₫',
    'vnd': '₫',
    '฿': '฿',
    'thb': '฿',
    '₽': '₽',
    '₺': '₺',
    '৳': '৳',
    'rp': 'Rp',
    'idr': 'Rp',
    r'r$': r'R$',
    r'$': r'$',
    'usd': r'$',
  };

  static final _money = RegExp(
    r'(?:(₹|€|£|¥|₩|₫|฿|₽|₺|৳|R\$|\$|\b(?:Rs|INR|EUR|GBP|JPY|CNY|KRW|VND|THB|Rp|IDR|USD))\.?\s*)?'
    r'(?<![\d.,/-])(\d{1,3}(?:[ .,’]\d{2,3})+(?:[.,]\d{1,2})?|\d+(?:[.,]\d{1,2})?)(?![\d/%-]|[.,]\d)'
    r'(?:\s*(₹|€|£|¥|₩|₫|฿|₽|₺|৳|\$|(?:INR|EUR|GBP|JPY|CNY|KRW|VND|THB|IDR|USD)\b))?',
    caseSensitive: false,
  );

  static final _totals = [
    RegExp(
      r'grand\s+total|total\s+(?:due|amount|payable|paid|a\s+pagar|à\s+payer|général|generale|ttc|geral)|amount\s+(?:due|payable|paid)|balance\s+due|net\s+(?:amount|payable)|gesamt\w*|zu\s+zahlen|totaalbedrag|итого|कुल|总计|合計|합계|tổng\s+cộng|รวมทั้งสิ้น|الإجمالي|genel\s+toplam',
      caseSensitive: false,
      unicode: true,
    ),
    RegExp(
      r'(?<!sub[\s-]?)\b(?:total|totaal|totale|toplam|summe|jumlah)\b',
      caseSensitive: false,
    ),
  ];

  static (double, String?)? _total(List<String> lines) {
    for (final words in _totals) {
      final found = <(double, String?)>[];
      for (final (index, line) in lines.indexed) {
        final word = words.firstMatch(line);
        if (word == null) continue;
        var amounts = _amounts(line.substring(word.end));
        if (amounts.isEmpty && index + 1 < lines.length) {
          amounts = _amounts(lines[index + 1]);
        }
        if (amounts.isNotEmpty) found.add(amounts.last);
      }
      if (found.isNotEmpty) {
        return found.reduce((a, b) => b.$1 >= a.$1 ? b : a);
      }
    }
    return null;
  }

  static List<(double, String?)> _amounts(String text) => [
    for (final match in _money.allMatches(_withoutDates(text)))
      if (parseAmount(match[2]!) case final value? when value > 0)
        (value, _signs[(match[1] ?? match[3])?.toLowerCase()]),
  ];

  static String _withoutDates(String text) => [
    _iso,
    _numeric,
    _dayMonth,
    _monthDay,
  ].fold(text, (rest, date) => rest.replaceAll(date, ' '));

  static double? parseAmount(String raw) {
    var text = raw.trim().replaceAll(RegExp(r'[\s’]'), '');
    final last = math.max(text.lastIndexOf('.'), text.lastIndexOf(','));
    if (last >= 0) {
      final decimals = text.length - last - 1;
      final whole = text.substring(0, last).replaceAll(RegExp('[.,]'), '');
      text = decimals == 1 || decimals == 2
          ? '$whole.${text.substring(last + 1)}'
          : '$whole${text.substring(last + 1)}';
    }
    final value = double.tryParse(text);
    return value == null || value > 1e9 ? null : value;
  }

  static String? _currencyOf(String text) {
    for (final match in _money.allMatches(text)) {
      final sign = _signs[(match[1] ?? match[3])?.toLowerCase()];
      if (sign != null) return sign;
    }
    return null;
  }
}
