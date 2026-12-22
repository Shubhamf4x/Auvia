import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/scope.dart';
import '../../services/ai/ai_engine.dart';
import '../../services/ai/assistant.dart';
import '../../widgets/ai_info.dart';
import '../../widgets/brand_star.dart';
import '../../widgets/common.dart';
import 'answer_view.dart';

class AiChatScreen extends StatefulWidget {
  final bool embedded;
  final String? initialPrompt;

  const AiChatScreen({super.key, this.embedded = false, this.initialPrompt});

  @override
  State<AiChatScreen> createState() => _AiChatScreenState();
}

class _AiChatScreenState extends State<AiChatScreen> {
  final _ctrl = TextEditingController();
  final _scroll = ScrollController();
  bool _busy = false;
  String _partial = '';
  ({String question, AiFailure reason})? _failed;
  bool _handledInitial = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_handledInitial && widget.initialPrompt != null) {
      _handledInitial = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _send(widget.initialPrompt!);
      });
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send(String text) async {
    if (text.trim().isEmpty || _busy) return;
    text = text.trim().length > 4000
        ? text.trim().substring(0, 4000)
        : text.trim();
    final state = AppScope.of(context);
    _ctrl.clear();
    state.addMessage(
      ChatMessage(
        id: 'u${DateTime.now().microsecondsSinceEpoch}',
        text: text.trim(),
        fromUser: true,
        at: DateTime.now(),
      ),
    );
    await _answer(text, state);
  }

  Future<void> _answer(String question, AppState state) async {
    setState(() {
      _busy = true;
      _failed = null;
    });
    _scrollToEnd();
    try {
      final assistant = Assistant(state);
      final newest = question == t(context, 'aiAsk2')
          ? assistant.newestDocument
          : null;
      final reply = newest == null
          ? await assistant.chat(question, onText: _onText)
          : AiReply(
              '${newest.title}\n\n${await assistant.document(newest, DocumentAction.summarize, onText: _onText)}',
            );
      if (reply.reminder case final reminder?) {
        state.addReminder(reminder.title, reminder.when);
      }
      if (reply.task case final task?) state.addTask(task);
      state.addMessage(
        ChatMessage(
          id: 'a${DateTime.now().microsecondsSinceEpoch}',
          text: reply.text,
          fromUser: false,
          at: DateTime.now(),
          action: reply.reminder != null
              ? ChatAction.reminder
              : reply.task != null
              ? ChatAction.task
              : null,
        ),
      );
    } on AiException catch (error) {
      _failed = (question: question, reason: error.reason);
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _partial = '';
    });
    _scrollToEnd();
  }

  void _onText(String text) {
    if (!mounted) return;
    setState(() => _partial = text);
    _scrollToEnd();
  }

  void _scrollToEnd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scroll.hasClients) return;
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return StateRefresher(
      builder: (context, state) {
        final empty = state.messages.isEmpty && !_busy && _failed == null;
        final body = SafeArea(
          bottom: false,
          child: Column(
            children: [
              _header(context, state),
              Expanded(
                child: empty ? _start(context) : _conversation(context, state),
              ),
              _composer(context),
            ],
          ),
        );
        return widget.embedded ? body : GlowScaffold(body: body);
      },
    );
  }

  Widget _header(BuildContext context, AppState state) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
      child: Row(
        children: [
          if (!widget.embedded) ...[
            CircleButton(
              icon: Symbols.arrow_back_rounded,
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onTap: () => Navigator.maybePop(context),
            ),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Text(
              t(context, 'aiAssistant'),
              style: AppText.sectionHeading,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          if (state.messages.isNotEmpty) ...[
            const SizedBox(width: 10),
            CircleButton(
              icon: Symbols.delete_sweep_rounded,
              tooltip: t(context, 'clearChat'),
              onTap: () => _confirmClear(context),
            ),
          ],
          const SizedBox(width: 10),
          CircleButton(
            icon: Symbols.info_rounded,
            tooltip: t(context, 'aiPrivacyL'),
            onTap: () => showAiInfoSheet(context),
          ),
        ],
      ),
    );
  }

  Widget _start(BuildContext context) {
    const ideas = [
      ('aiAsk1', Symbols.receipt_long_rounded),
      ('aiAsk2', Symbols.summarize_rounded),
      ('aiAsk3', Symbols.history_rounded),
    ];
    return LayoutBuilder(
      builder: (context, space) => SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: space.maxHeight),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.end,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 16),
              const BrandStar(size: 92),
              const SizedBox(height: 24),
              Text(t(context, 'askAnything'), style: AppText.display),
              const SizedBox(height: 26),
              for (final (key, icon) in ideas)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: GlassRow(
                    icon: icon,
                    label: t(context, key),
                    disc: true,
                    trailing: Icon(
                      Symbols.arrow_outward_rounded,
                      size: 19,
                      color: AppColors.textSecondary,
                    ),
                    onTap: () => _send(t(context, key)),
                  ),
                ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ),
    );
  }

  Widget _conversation(BuildContext context, AppState state) {
    final entries = [
      for (final message in state.messages)
        message.fromUser
            ? _question(message.text)
            : AnswerView(text: message.text, action: message.action),
      if (_partial.isNotEmpty)
        AnswerView(text: _partial, complete: false)
      else if (_busy)
        _thinking(context),
      if (_failed case final failed?) _failure(context, state, failed),
    ];
    return ShaderMask(
      blendMode: BlendMode.dstIn,
      shaderCallback: (area) => LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: const [Colors.transparent, Colors.black],
        stops: [0, math.min(1, 22 / area.height)],
      ).createShader(area),
      child: Align(
        alignment: Alignment.topCenter,
        child: ListView.builder(
          controller: _scroll,
          reverse: true,
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
          itemCount: entries.length,
          itemBuilder: (_, index) => entries[entries.length - 1 - index],
        ),
      ),
    );
  }

  Widget _composer(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    const clear = InputBorder.none;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        6,
        16,
        (widget.embedded ? bottom : math.max(bottom, 8)) + 8,
      ),
      child: CustomPaint(
        foregroundPainter: GlassBorder(radius: 30, strength: 1.3),
        child: Material(
          color: Color.alphaBlend(AppColors.card, AppColors.surfaceAlt),
          borderRadius: BorderRadius.circular(30),
          clipBehavior: Clip.antiAlias,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  style: AppText.bodyStrong,
                  minLines: 1,
                  maxLines: 5,
                  keyboardType: TextInputType.text,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.send,
                  onSubmitted: _send,
                  decoration: InputDecoration(
                    hintText: t(context, 'askAI'),
                    filled: false,
                    border: clear,
                    enabledBorder: clear,
                    focusedBorder: clear,
                    contentPadding: const EdgeInsetsDirectional.fromSTEB(
                      22,
                      19,
                      8,
                      19,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(6),
                child: ListenableBuilder(
                  listenable: _ctrl,
                  builder: (context, _) => _sendButton(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sendButton(BuildContext context) {
    final ready = !_busy && _ctrl.text.trim().isNotEmpty;
    return Semantics(
      button: true,
      enabled: ready,
      label: t(context, 'askAI'),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 160),
        opacity: ready ? 1 : 0.45,
        child: Material(
          shape: const CircleBorder(),
          clipBehavior: Clip.antiAlias,
          child: Ink(
            decoration: BoxDecoration(gradient: AppColors.aiGradient),
            child: InkWell(
              onTap: ready ? () => _send(_ctrl.text) : null,
              child: const SizedBox.square(
                dimension: 48,
                child: Icon(
                  Symbols.arrow_upward_rounded,
                  size: 23,
                  color: Colors.white,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _confirmClear(BuildContext context) {
    final state = AppScope.of(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(t(context, 'clearChat'), style: AppText.sectionHeading),
        content: Text(t(context, 'clearChatQ'), style: AppText.body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t(context, 'cancel')),
          ),
          TextButton(
            onPressed: () {
              state.clearChat();
              Navigator.pop(ctx);
            },
            child: Text(
              t(context, 'clearChat'),
              style: TextStyle(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
  }

  Widget _failure(
    BuildContext context,
    AppState state,
    ({String question, AiFailure reason}) failed,
  ) {
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              aiErrorText(context, failed.reason),
              style: AppText.bodyStrong,
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (failed.reason == AiFailure.plan)
                  PillChip(
                    label: t(context, 'planSee'),
                    selected: true,
                    onTap: () => Navigator.pushNamed(context, '/plans'),
                  ),
                PillChip(
                  label: t(context, 'tryAgain'),
                  icon: Symbols.refresh_rounded,
                  selected: failed.reason != AiFailure.plan,
                  onTap: () => _answer(failed.question, state),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _thinking(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 22),
      child: Row(
        children: [
          const PulsingStar(size: 24),
          const SizedBox(width: 12),
          Expanded(child: Text(t(context, 'thinking'), style: AppText.body)),
        ],
      ),
    );
  }

  Widget _question(String text) {
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Container(
        margin: const EdgeInsetsDirectional.only(top: 22, start: 52),
        padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.accentDim,
          borderRadius: BorderRadius.circular(22),
        ),
        child: Text(text, style: AppText.bodyStrong.copyWith(fontSize: 15)),
      ),
    );
  }
}
