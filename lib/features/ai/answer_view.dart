import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/fmt.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/scope.dart';
import '../../widgets/common.dart';
import '../../widgets/orb.dart';

List<LifeItem> mentionedItems(String text, List<LifeItem> items) {
  final found = <String, LifeItem>{};
  for (final item in items) {
    final title = item.title.trim();
    if (title.length < 4 || found.containsKey(title.toLowerCase())) continue;
    final mention = RegExp(
      '(?<![\\p{L}\\p{N}])${RegExp.escape(title)}(?![\\p{L}\\p{N}])',
      caseSensitive: false,
      unicode: true,
    );
    if (mention.hasMatch(text)) found[title.toLowerCase()] = item;
  }
  return found.values.take(3).toList();
}

class AnswerView extends StatelessWidget {
  final String text;
  final ChatAction? action;
  final bool complete;
  final DateTime? at;

  const AnswerView({
    super.key,
    required this.text,
    this.action,
    this.complete = true,
    this.at,
  });

  @override
  Widget build(BuildContext context) {
    final sources = complete && action == null
        ? mentionedItems(text, AppScope.of(context).items)
        : const <LifeItem>[];
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Orb(size: 34, thinking: !complete),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  ['Auvia', if (at case final at?) Fmt.time12(at)].join(' · '),
                  style: AppText.caption,
                ),
                const SizedBox(height: 5),
                _AnswerText(text),
                for (final item in sources)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: _LinkRow(
                      icon: ItemTypeBadge.icon(item.type),
                      color: ItemTypeBadge.color(item.type),
                      label: item.title,
                      onTap: () => Navigator.pushNamed(
                        context,
                        item.type == ItemType.note ? '/note-edit' : '/document',
                        arguments: item.id,
                      ),
                    ),
                  ),
                if (action case final action?)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: switch (action) {
                      ChatAction.reminder => _LinkRow(
                        icon: Symbols.notifications_rounded,
                        color: AppColors.accentSoft,
                        label: t(context, 'remindersT'),
                        onTap: () =>
                            Navigator.pushNamed(context, '/reminders-page'),
                      ),
                      ChatAction.task => _LinkRow(
                        icon: Symbols.check_circle_rounded,
                        color: AppColors.accentSoft,
                        label: t(context, 'tasks'),
                        onTap: () =>
                            Navigator.pushNamed(context, '/tasks-page'),
                      ),
                    },
                  ),
                if (complete && action == null) _CopyButton(text),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _AnswerText extends StatelessWidget {
  static final _bullet = RegExp(r'^\s*[-•*–]\s+(.+)$');
  static final _number = RegExp(r'^\s*(\d{1,2}[.)])\s+(.+)$');
  static final _lead = RegExp(r'^([^:\n]{2,48}):\s+(.+)$');

  final String text;
  const _AnswerText(this.text);

  @override
  Widget build(BuildContext context) {
    final style = AppText.body.copyWith(
      fontSize: 15,
      height: 1.5,
      color: AppColors.textPrimary,
    );
    final blocks = <Widget>[];
    final paragraph = <String>[];
    void add(Widget block, double gap) => blocks.add(
      Padding(
        padding: EdgeInsets.only(top: blocks.isEmpty ? 0 : gap),
        child: block,
      ),
    );
    void endParagraph() {
      if (paragraph.isEmpty) return;
      add(Text(paragraph.join('\n'), style: style), 12);
      paragraph.clear();
    }

    for (final line in text.split('\n')) {
      final bullet = _bullet.firstMatch(line);
      final number = _number.firstMatch(line);
      if (bullet == null && number == null) {
        line.trim().isEmpty ? endParagraph() : paragraph.add(line.trim());
        continue;
      }
      endParagraph();
      add(
        _point(number?.group(1), bullet?.group(1) ?? number!.group(2)!, style),
        8,
      );
    }
    endParagraph();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: blocks,
    );
  }

  Widget _point(String? number, String content, TextStyle style) {
    final lead = _lead.firstMatch(content);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (number != null)
          Text(
            number,
            style: style.copyWith(
              color: AppColors.accentSoft,
              fontWeight: FontWeight.w600,
            ),
          )
        else
          Text('•', style: style.copyWith(color: AppColors.accentSoft)),
        const SizedBox(width: 10),
        Expanded(
          child: lead == null
              ? Text(content, style: style)
              : Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '${lead.group(1)}\n',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      TextSpan(
                        text: lead.group(2),
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                  style: style,
                ),
        ),
      ],
    );
  }
}

class _LinkRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback onTap;

  const _LinkRow({
    required this.icon,
    required this.color,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => AppCard(
    onTap: onTap,
    padding: const EdgeInsets.fromLTRB(9, 9, 12, 9),
    child: Row(
      children: [
        IconDisc(icon: icon, color: color, size: 38),
        const SizedBox(width: 11),
        Expanded(
          child: Text(
            label,
            style: AppText.bodyStrong,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        const SizedBox(width: 6),
        Icon(
          Symbols.chevron_right_rounded,
          size: 20,
          color: AppColors.textSecondary,
        ),
      ],
    ),
  );
}

class _CopyButton extends StatefulWidget {
  final String text;
  const _CopyButton(this.text);

  @override
  State<_CopyButton> createState() => _CopyButtonState();
}

class _CopyButtonState extends State<_CopyButton> {
  Timer? _reset;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.text));
    if (!mounted) return;
    setState(() {
      _reset?.cancel();
      _reset = Timer(
        const Duration(seconds: 2),
        () => setState(() => _reset = null),
      );
    });
  }

  @override
  Widget build(BuildContext context) => Transform.translate(
    offset: Offset(
      Directionality.of(context) == TextDirection.ltr ? -14 : 14,
      0,
    ),
    child: IconButton(
      tooltip: MaterialLocalizations.of(context).copyButtonLabel,
      onPressed: _copy,
      icon: Icon(
        _reset == null ? Symbols.content_copy_rounded : Symbols.check_rounded,
        size: 18,
        color: _reset == null ? AppColors.textSecondary : AppColors.success,
      ),
    ),
  );
}
