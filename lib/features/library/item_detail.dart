import 'dart:io';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:image_picker/image_picker.dart';

import '../../core/fmt.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/app_state.dart';
import '../../data/scope.dart';
import '../../services/ai/ai_engine.dart';
import '../../services/ai/assistant.dart';
import '../../widgets/ai_settings.dart';
import '../../widgets/common.dart';

void openItem(BuildContext context, LifeItem item) {
  if (item.type == ItemType.note) {
    Navigator.pushNamed(context, '/note-edit', arguments: item.id);
  } else {
    Navigator.pushNamed(context, '/document', arguments: item.id);
  }
}

class DocumentDetailScreen extends StatelessWidget {
  final String itemId;
  const DocumentDetailScreen({super.key, required this.itemId});

  @override
  Widget build(BuildContext context) {
    return StateRefresher(
      builder: (context, state) {
        LifeItem? item;
        for (final i in state.items) {
          if (i.id == itemId) item = i;
        }
        if (item == null) {
          return const GlowScaffold(
            body: Center(child: Text('Item not found')),
          );
        }
        return _DetailBody(item: item);
      },
    );
  }
}

class _DetailBody extends StatefulWidget {
  final LifeItem item;
  const _DetailBody({required this.item});

  @override
  State<_DetailBody> createState() => _DetailBodyState();
}

class _DetailBodyState extends State<_DetailBody> {
  String? _aiResult;
  bool _busy = false;
  bool _taskAdded = false;

  Future<void> _run(DocumentAction action) async {
    final state = AppScope.of(context);
    if (state.aiEngine == null) {
      await showAiSettingsSheet(context);
      if (!mounted || state.aiEngine == null) return;
    }
    final item = widget.item;
    if (item.content.trim().isEmpty) {
      return setState(() => _aiResult = t(context, 'noText'));
    }
    setState(() {
      _busy = true;
      _aiResult = null;
    });
    String result;
    try {
      result = await Assistant(state).document(
        item,
        action,
        onText: (text) {
          if (mounted) setState(() => _aiResult = text);
        },
      );
      if (action == DocumentAction.summarize) {
        item.aiSummary = result;
        state.updateItem(item);
      }
    } on AiException catch (error) {
      if (!mounted) return;
      result = aiErrorText(context, error.reason);
    }
    if (!mounted) return;
    setState(() {
      _aiResult = result;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final state = AppScope.of(context);
    final c = ItemTypeBadge.color(item.type);
    return GlowScaffold(
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            Row(
              children: [
                CircleButton(
                  icon: Symbols.arrow_back_rounded,
                  onTap: () => Navigator.pop(context),
                ),
                Expanded(
                  child: Text(
                    t(context, 'tDocument'),
                    textAlign: TextAlign.center,
                    style: AppText.sectionHeading,
                  ),
                ),
                CircleButton(
                  icon: item.important
                      ? Symbols.bookmark_rounded
                      : Symbols.bookmark_rounded,
                  filledIcon: item.important,
                  color: item.important ? AppColors.highlight : null,
                  onTap: () => state.toggleImportant(item),
                ),
                const SizedBox(width: 8),
                CircleButton(
                  icon: Symbols.delete_rounded,
                  onTap: () {
                    state.deleteItem(item.id);
                    Navigator.pop(context);
                  },
                ),
              ],
            ),
            const SizedBox(height: 18),
            Container(
              height: 230,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [c.withValues(alpha: 0.32), AppColors.card],
                ),
                borderRadius: BorderRadius.circular(34),
                border: Border.all(color: AppColors.borderSoft),
              ),
              child: item.imagePath != null
                  ? ClipRRect(
                      borderRadius: BorderRadius.circular(33),
                      child: Image.file(
                        File(item.imagePath!),
                        cacheWidth: 720,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => _previewIcon(item, c),
                      ),
                    )
                  : _previewIcon(item, c),
            ),
            const SizedBox(height: 18),
            Text(item.title, style: AppText.pageTitle),
            const SizedBox(height: 4),
            Text(
              '${itemTypeLabel(context, item.type)} · ${item.category} · ${t(context, 'added')} ${Fmt.relative(item.createdAt)}',
              style: AppText.caption,
            ),
            const SizedBox(height: 16),

            AppCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Symbols.auto_awesome_rounded,
                        color: AppColors.accentSoft,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Text(t(context, 'aiSummary'), style: AppText.cardTitle),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    item.aiSummary ??
                        (item.content.trim().isEmpty
                            ? t(context, 'noText')
                            : item.content.trim()),
                    style: AppText.body,
                    maxLines: item.aiSummary == null ? 3 : null,
                    overflow: item.aiSummary == null
                        ? TextOverflow.ellipsis
                        : null,
                  ),
                  if (item.keyPoints.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    ...item.keyPoints.map(
                      (p) => Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '•  ',
                              style: TextStyle(color: AppColors.accentSoft),
                            ),
                            Expanded(child: Text(p, style: AppText.bodyStrong)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),

            SectionHeader(t(context, 'categories')),
            AppCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              onTap: () => _chooseCategory(context, item),
              child: Row(
                children: [
                  Icon(
                    ItemTypeBadge.icon(item.type),
                    color: ItemTypeBadge.color(item.type),
                    size: 22,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.category,
                          style: AppText.cardTitle,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          t(context, 'saveToLibrary'),
                          style: AppText.caption.copyWith(fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    Symbols.chevron_right_rounded,
                    color: AppColors.textFaint,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            Row(
              children: [
                _aiAction(t(context, 'summarizeA'), DocumentAction.summarize),
                const SizedBox(width: 10),
                _aiAction(t(context, 'explainA'), DocumentAction.explain),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                _aiAction(t(context, 'extractA'), DocumentAction.extract),
                const SizedBox(width: 10),
                Expanded(
                  child: PrimaryButton(
                    label: t(context, 'askAI'),
                    icon: Symbols.auto_awesome_rounded,
                    solid: false,
                    onTap: () => Navigator.pushNamed(context, '/ai'),
                  ),
                ),
              ],
            ),

            if (_busy) ...[
              const SizedBox(height: 18),
              Row(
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
                  Text(
                    t(context, 'thinking'),
                    style: AppText.caption.copyWith(
                      color: AppColors.accentSoft,
                    ),
                  ),
                ],
              ),
            ],

            if (_aiResult != null) ...[
              const SizedBox(height: 16),
              AppCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Symbols.auto_awesome_rounded,
                          color: AppColors.accentSoft,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          t(context, 'aiAnalysis'),
                          style: AppText.cardTitle,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(_aiResult!, style: AppText.body),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 16),

            SectionHeader(t(context, 'content')),
            AppCard(child: Text(item.content, style: AppText.body)),

            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: PrimaryButton(
                    label: t(context, 'createTask'),
                    icon: Symbols.check_circle_rounded,
                    onTap: () {
                      if (_taskAdded) return;
                      _taskAdded = true;
                      state.addTask(
                        item.title.toLowerCase().contains('bill')
                            ? 'Pay ${item.title}'
                            : 'Follow up: ${item.title}',
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Task added: ${item.title}')),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: PrimaryButton(
                    label: t(context, 'remindMe'),
                    icon: Symbols.alarm_rounded,
                    solid: false,
                    onTap: () => Navigator.pushNamed(
                      context,
                      '/reminder-new',
                      arguments: item.title.toLowerCase().contains('bill')
                          ? 'Pay ${item.title}'
                          : 'Follow up: ${item.title}',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _chooseCategory(BuildContext context, LifeItem item) async {
    final state = AppScope.of(context);
    await showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  t(context, 'categories'),
                  style: AppText.sectionHeading,
                ),
              ),
              const SizedBox(height: 6),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    ...ItemType.values.map((type) {
                      final isCurrent =
                          identical(item.type, type) &&
                          item.category == type.label;
                      return ListTile(
                        dense: true,
                        leading: Icon(
                          ItemTypeBadge.icon(type),
                          color: ItemTypeBadge.color(type),
                          size: 21,
                        ),
                        title: Text(
                          itemTypePlural(context, type),
                          style: AppText.bodyStrong,
                        ),
                        trailing: isCurrent
                            ? Icon(
                                Symbols.check_rounded,
                                color: AppColors.accentSoft,
                                size: 20,
                              )
                            : null,
                        onTap: () {
                          item.type = type;
                          item.category = type.label;
                          state.updateItem(item);
                          Navigator.pop(ctx);
                        },
                      );
                    }),
                    ...state.customCategories.map((name) {
                      final isCurrent = item.category == name;
                      return ListTile(
                        dense: true,
                        leading: Icon(
                          Symbols.folder_special_rounded,
                          color: AppColors.accentSoft,
                          size: 21,
                        ),
                        title: Text(name, style: AppText.bodyStrong),
                        trailing: isCurrent
                            ? Icon(
                                Symbols.check_rounded,
                                color: AppColors.accentSoft,
                                size: 20,
                              )
                            : null,
                        onTap: () {
                          item.category = name;
                          state.updateItem(item);
                          Navigator.pop(ctx);
                        },
                      );
                    }),
                    ListTile(
                      dense: true,
                      leading: Icon(
                        Symbols.add_circle_rounded,
                        color: AppColors.accentSoft,
                        size: 21,
                      ),
                      title: Text(
                        t(context, 'newCategory'),
                        style: AppText.bodyStrong,
                      ),
                      onTap: () async {
                        Navigator.pop(ctx);
                        final ctrl = TextEditingController();
                        final name = await showDialog<String>(
                          context: context,
                          builder: (dlgCtx) => AlertDialog(
                            backgroundColor: AppColors.surface,
                            title: Text(
                              t(context, 'newCategory'),
                              style: AppText.sectionHeading,
                            ),
                            content: TextField(
                              controller: ctrl,
                              autofocus: true,
                              style: AppText.bodyStrong,
                              decoration: const InputDecoration(
                                hintText: 'Travel, Work, Ideas...',
                              ),
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dlgCtx),
                                child: Text(t(context, 'cancel')),
                              ),
                              TextButton(
                                onPressed: () =>
                                    Navigator.pop(dlgCtx, ctrl.text.trim()),
                                child: Text(t(context, 'save')),
                              ),
                            ],
                          ),
                        );
                        if (name != null && name.isNotEmpty) {
                          state.addCustomCategory(name);
                          item.category = name;
                          state.updateItem(item);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(t(context, 'saveToLibrary'))));
    }
  }

  Widget _previewIcon(LifeItem item, Color c) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(ItemTypeBadge.icon(item.type), color: c, size: 52),
          const SizedBox(height: 10),
          Text(
            'DOCUMENT PREVIEW',
            style: AppText.label.copyWith(
              color: AppColors.textFaint,
              letterSpacing: 1.4,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }

  Widget _aiAction(String label, DocumentAction action) {
    return Expanded(
      child: PrimaryButton(
        label: label,
        icon: Symbols.auto_awesome_rounded,
        solid: false,
        onTap: _busy ? null : () => _run(action),
      ),
    );
  }
}

class CategoryScreen extends StatelessWidget {
  final dynamic filter;
  const CategoryScreen({super.key, required this.filter});

  @override
  Widget build(BuildContext context) {
    final bool isCustom =
        filter is String && filter.toString().startsWith('__custom:');
    final String customName = isCustom ? filter.toString().substring(9) : '';
    final title = isCustom
        ? customName
        : itemTypePlural(context, filter as ItemType);
    return StateRefresher(
      builder: (context, state) {
        final list = isCustom
            ? state.items.where((i) => i.category == customName).toList()
            : state.itemsOfType(filter);
        list.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return GlowScaffold(
          body: SafeArea(
            bottom: false,
            child: Stack(
              children: [
                ListView(
                  padding: EdgeInsets.fromLTRB(20, 8, 20, bottomInset(context)),
                  children: [
                    TopBar(
                      title: title,
                      trailing: CircleButton(
                        icon: Symbols.add_rounded,
                        onTap: () => _addMediaSheet(
                          context,
                          state,
                          type: isCustom ? ItemType.document : filter,
                          categoryName: isCustom ? customName : null,
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (list.isEmpty)
                      EmptyState(
                        icon: Symbols.inbox_rounded,
                        title: t(context, 'noResults'),
                        message: t(context, 'noActivityHint'),
                      )
                    else
                      ...list.map(
                        (i) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: ItemTile(
                            item: i,
                            onTap: () => openItem(context, i),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _addMediaSheet(
    BuildContext context,
    AppState state, {
    required ItemType type,
    String? categoryName,
  }) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 14),
            Text(t(context, 'uploadT'), style: AppText.sectionHeading),
            const SizedBox(height: 8),
            ListTile(
              leading: Icon(
                Symbols.camera_alt_rounded,
                color: AppColors.accentSoft,
              ),
              title: Text(t(context, 'scanTitle'), style: AppText.bodyStrong),
              onTap: () => Navigator.pop(ctx, ImageSource.camera),
            ),
            ListTile(
              leading: Icon(
                Symbols.photo_library_rounded,
                color: AppColors.accentSoft,
              ),
              title: Text(
                t(context, 'chooseFromGallery'),
                style: AppText.bodyStrong,
              ),
              onTap: () => Navigator.pop(ctx, ImageSource.gallery),
            ),
            const SizedBox(height: 10),
          ],
        ),
      ),
    );
    if (source == null || !context.mounted) return;

    final picker = ImagePicker();
    XFile? x;
    try {
      x = await picker.pickImage(source: source);
    } catch (_) {
      x = null;
    }
    if (x == null || !context.mounted) return;

    final persisted = await state.persistImage(x.path);

    final defaultCategory = categoryName ?? type.label;
    final analysis = await Assistant(state).scan(persisted!);

    final item = LifeItem(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      type: type,
      title: analysis.title,
      category: analysis.category,
      content: analysis.extractedText,
      keyPoints: analysis.keyInfo,
      imagePath: persisted,
      createdAt: DateTime.now(),
    );
    item.category = defaultCategory;
    state.addItem(item);
    if (!context.mounted) return;
    Navigator.pushNamed(context, '/document', arguments: item.id);
  }
}
