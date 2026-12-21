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
import '../../services/ai/phone_ai.dart';
import '../../widgets/ai_settings.dart';
import '../../widgets/common.dart';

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
        _scroll.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return StateRefresher(
      builder: (context, state) {
        final connected = state.aiEngine != null;
        final header = Column(
          children: [
            const SizedBox(height: 10),
            const HeroOrb(icon: Symbols.auto_awesome_rounded, size: 128),
            const SizedBox(height: 24),
            Text(t(context, 'aiAssistant'), style: AppText.display),
            const SizedBox(height: 4),
            Text(t(context, 'askAnything'), style: AppText.body),
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () => _openAiSettings(context),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: connected
                      ? AppColors.success.withValues(alpha: 0.12)
                      : AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: connected
                        ? AppColors.success.withValues(alpha: 0.4)
                        : AppColors.border,
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      connected
                          ? Symbols.check_circle_rounded
                          : Symbols.download_rounded,
                      size: 14,
                      color: connected
                          ? AppColors.success
                          : AppColors.textFaint,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        _statusLabel(context, state),
                        style: AppText.caption.copyWith(
                          fontSize: 11.5,
                          color: connected
                              ? AppColors.success
                              : AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                for (final key in const ['aiAsk1', 'aiAsk2', 'aiAsk3'])
                  _chip(t(context, key)),
              ],
            ),
          ],
        );

        final messages = state.messages;

        final body = SafeArea(
          bottom: false,
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        children: [
                          if (!widget.embedded)
                            CircleButton(
                              icon: Symbols.arrow_back_rounded,
                              onTap: () => Navigator.maybePop(context),
                            ),
                          const Spacer(),
                          if (messages.isNotEmpty)
                            CircleButton(
                              icon: Symbols.delete_sweep_rounded,
                              tooltip: t(context, 'clearChat'),
                              onTap: () => _confirmClear(context),
                            ),
                          const SizedBox(width: 10),
                          CircleButton(
                            icon: Symbols.tune_rounded,
                            tooltip: t(context, 'aiConnectionL'),
                            onTap: () => _openAiSettings(context),
                          ),
                        ],
                      ),
                    ),
                    if (messages.isEmpty) header,
                    ...messages.map(_bubble),
                    if (_partial.isNotEmpty) _answerBubble(_partial),
                    if (_failed case final failed?)
                      _failure(context, state, failed),
                    if (_busy && _partial.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8, left: 4),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                color: AppColors.accent,
                                strokeWidth: 2,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                t(context, 'thinking'),
                                style: AppText.caption.copyWith(
                                  color: AppColors.accentSoft,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 8),
                  ],
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  20,
                  8,
                  20,
                  (widget.embedded
                          ? MediaQuery.paddingOf(context).bottom
                          : math.max(MediaQuery.paddingOf(context).bottom, 8)) +
                      8,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _ctrl,
                        style: AppText.bodyStrong,
                        textInputAction: TextInputAction.send,
                        onSubmitted: _send,
                        decoration: InputDecoration(
                          hintText: t(context, 'askAnything'),
                          fillColor: AppColors.surfaceAlt,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    CircleButton(
                      icon: Symbols.arrow_upward_rounded,
                      solid: true,
                      size: 54,
                      onTap: () => _send(_ctrl.text),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
        return widget.embedded ? body : GlowScaffold(body: body);
      },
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

  void _openAiSettings(BuildContext context) {
    showAiSettingsSheet(context);
  }

  String _statusLabel(BuildContext context, AppState state) {
    if (state.phoneAi?.status == PhoneAiStatus.downloading) {
      return '${t(context, 'aiPhone')} · ${state.phoneAi!.progress}%';
    }
    return t(context, state.aiEngine == null ? 'aiSetup' : 'aiPhone');
  }

  Widget _failure(
    BuildContext context,
    AppState state,
    ({String question, AiFailure reason}) failed,
  ) {
    final setUp = failed.reason == AiFailure.notReady;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(aiErrorText(context, failed.reason), style: AppText.body),
            const SizedBox(height: 12),
            PrimaryButton(
              label: t(context, setUp ? 'aiSetup' : 'tryAgain'),
              onTap: () async {
                if (setUp) {
                  await showAiSettingsSheet(context);
                  if (!mounted || state.aiEngine == null) return;
                }
                await _answer(failed.question, state);
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(String s) {
    return PillChip(
      label: s,
      icon: Symbols.auto_awesome_rounded,
      onTap: () => _send(s),
    );
  }

  Widget _bubble(ChatMessage m) {
    if (m.fromUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(top: 10, left: 48),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
          decoration: BoxDecoration(
            gradient: AppColors.aiGradient,
            borderRadius: BorderRadius.circular(24)
                .copyWith(bottomRight: const Radius.circular(6)),
          ),
          child: Text(
            m.text,
            style: AppText.bodyStrong.copyWith(color: Colors.white),
          ),
        ),
      );
    }
    return _answerBubble(m.text);
  }

  Widget _answerBubble(String text) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(top: 10, right: 48),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(24)
              .copyWith(bottomLeft: const Radius.circular(6)),
          border: Border.all(color: AppColors.borderSoft),
        ),
        child: Text(
          text,
          style: AppText.body.copyWith(color: AppColors.textPrimary),
        ),
      ),
    );
  }
}
