import 'dart:io';

import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/fmt.dart';
import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/app_state.dart';
import '../../data/models.dart';
import '../../data/scope.dart';
import '../../widgets/common.dart';
import 'item_detail.dart';

enum _Sort {
  newest('sortNewest'),
  oldest('sortOldest'),
  name('sortName');

  final String label;
  const _Sort(this.label);
}

class LibraryScreen extends StatefulWidget {
  final bool embedded;
  const LibraryScreen({super.key, this.embedded = false});

  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen> {
  bool _onlyImportant = false;
  _Sort _sort = _Sort.newest;

  List<LifeItem> _files(AppState state) {
    final files = [
      for (final item in state.recentItems)
        if (!_onlyImportant || item.important) item,
    ];
    return switch (_sort) {
      _Sort.newest => files,
      _Sort.oldest => files.reversed.toList(),
      _Sort.name =>
        files..sort(
          (a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()),
        ),
    };
  }

  @override
  Widget build(BuildContext context) => StateRefresher(
    builder: (context, state) {
      final files = _files(state);
      final body = SafeArea(
        bottom: false,
        child: CustomScrollView(
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              sliver: SliverList.list(
                children: [
                  _header(context),
                  GlassRow(
                    icon: Symbols.search_rounded,
                    label: t(context, 'searchEverything'),
                    muted: true,
                    onTap: () => Navigator.pushNamed(context, '/search'),
                  ),
                  SectionHeader(t(context, 'categories')),
                ],
              ),
            ),
            SliverToBoxAdapter(child: _Categories(state: state)),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 14),
              sliver: SliverToBoxAdapter(child: _filters(context, state)),
            ),
            SliverPadding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, bottomInset(context)),
              sliver: files.isEmpty
                  ? SliverToBoxAdapter(child: _empty(context, state))
                  : state.libraryGrid
                  ? SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 240,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        mainAxisExtent:
                            138 + MediaQuery.textScalerOf(context).scale(52),
                      ),
                      itemCount: files.length,
                      itemBuilder: (_, index) => _FileCard(files[index]),
                    )
                  : SliverList.separated(
                      itemCount: files.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, index) => ItemTile(
                        item: files[index],
                        onTap: () => openItem(context, files[index]),
                      ),
                    ),
            ),
          ],
        ),
      );
      return widget.embedded ? body : GlowScaffold(body: body);
    },
  );

  Widget _header(BuildContext context) {
    final add = CircleButton(
      icon: Symbols.add_rounded,
      solid: true,
      tooltip: t(context, 'importToLibrary'),
      onTap: () => Navigator.pushNamed(context, '/upload'),
    );
    if (!widget.embedded) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: TopBar(title: t(context, 'library'), trailing: add),
      );
    }
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(4, 14, 0, 18),
      child: Row(
        children: [
          Expanded(child: Text(t(context, 'library'), style: AppText.display)),
          add,
        ],
      ),
    );
  }

  Widget _filters(BuildContext context, AppState state) => Row(
    children: [
      Expanded(
        child: SingleChildScrollView(
          clipBehavior: Clip.none,
          scrollDirection: Axis.horizontal,
          child: Row(
            spacing: 8,
            children: [
              PillChip(
                label: '${t(context, 'allFiles')}  ${state.items.length}',
                selected: !_onlyImportant,
                onTap: () => setState(() => _onlyImportant = false),
              ),
              PillChip(
                label: t(context, 'important'),
                icon: Symbols.bookmark_rounded,
                selected: _onlyImportant,
                onTap: () => setState(() => _onlyImportant = true),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(width: 8),
      PopupMenuButton<_Sort>(
        tooltip: t(context, _sort.label),
        initialValue: _sort,
        onSelected: (sort) => setState(() => _sort = sort),
        itemBuilder: (context) => [
          for (final sort in _Sort.values)
            PopupMenuItem(value: sort, child: Text(t(context, sort.label))),
        ],
        child: const IgnorePointer(
          child: CircleButton(icon: Symbols.swap_vert_rounded, size: 42),
        ),
      ),
      const SizedBox(width: 8),
      CircleButton(
        icon: state.libraryGrid
            ? Symbols.view_list_rounded
            : Symbols.grid_view_rounded,
        size: 42,
        tooltip: t(context, state.libraryGrid ? 'viewList' : 'viewGrid'),
        onTap: () => state.setLibraryGrid(!state.libraryGrid),
      ),
    ],
  );

  Widget _empty(BuildContext context, AppState state) => state.items.isEmpty
      ? EmptyState(
          icon: Symbols.folder_open_rounded,
          title: t(context, 'noActivityYet'),
          message: t(context, 'noActivityHint'),
        )
      : EmptyState(
          icon: Symbols.bookmark_rounded,
          title: t(context, 'noResults'),
        );
}

class _Categories extends StatelessWidget {
  final AppState state;
  const _Categories({required this.state});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 82 + MediaQuery.textScalerOf(context).scale(24),
    child: ListView(
      clipBehavior: Clip.none,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      children: [
        for (final type in ItemType.values)
          if (!state.isCategoryHidden(type.name))
            _CategoryCard(
              icon: ItemTypeBadge.icon(type),
              color: ItemTypeBadge.vivid(type),
              label: itemTypePlural(context, type),
              files: state.itemsOfType(type),
              onTap: () =>
                  Navigator.pushNamed(context, '/category', arguments: type),
              onLongPress: () => _confirmRemove(
                context,
                itemTypePlural(context, type),
                () => state.hideCategory(type.name),
              ),
            ),
        for (final name in state.customCategories)
          _CategoryCard(
            icon: Symbols.folder_special_rounded,
            color: AppColors.pill,
            label: name,
            files: state.itemsInCategory(name),
            onTap: () => Navigator.pushNamed(
              context,
              '/category',
              arguments: '__custom:$name',
            ),
            onLongPress: () => _confirmRemove(
              context,
              name,
              () => state.removeCustomCategory(name),
            ),
          ),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 128),
          child: AppCard(
            padding: const EdgeInsets.all(14),
            onTap: () => _addCategory(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const IconDisc(icon: Symbols.add_rounded, size: 44),
                const SizedBox(height: 10),
                Text(t(context, 'newCategory'), style: AppText.cardTitle),
              ],
            ),
          ),
        ),
      ],
    ),
  );

  Future<void> _confirmRemove(
    BuildContext context,
    String name,
    VoidCallback remove,
  ) => showDialog(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(name, style: AppText.sectionHeading),
      content: Text(t(context, 'removeCategoryMsg'), style: AppText.body),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: Text(t(context, 'cancel')),
        ),
        TextButton(
          onPressed: () {
            remove();
            Navigator.pop(dialog);
          },
          child: Text(
            t(context, 'removeA'),
            style: TextStyle(color: AppColors.danger),
          ),
        ),
      ],
    ),
  );

  Future<void> _addCategory(BuildContext context) {
    var name = '';
    final removed = [
      for (final type in ItemType.values)
        if (state.isCategoryHidden(type.name)) type,
    ];
    return showDialog(
      context: context,
      builder: (dialog) => AlertDialog(
        scrollable: true,
        title: Text(t(context, 'newCategory'), style: AppText.sectionHeading),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              autofocus: true,
              style: AppText.bodyStrong,
              decoration: const InputDecoration(
                hintText: 'Travel, Work, Ideas...',
              ),
              onChanged: (text) => name = text,
            ),
            if (removed.isNotEmpty) ...[
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final type in removed)
                    PillChip(
                      icon: Symbols.add_rounded,
                      label: itemTypePlural(context, type),
                      onTap: () {
                        state.unhideCategory(type.name);
                        Navigator.pop(dialog);
                      },
                    ),
                ],
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog),
            child: Text(t(context, 'cancel')),
          ),
          TextButton(
            onPressed: () {
              state.addCustomCategory(name);
              Navigator.pop(dialog);
            },
            child: Text(t(context, 'save')),
          ),
        ],
      ),
    );
  }
}

class _CategoryCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final List<LifeItem> files;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  const _CategoryCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.files,
    required this.onTap,
    required this.onLongPress,
  });

  @override
  Widget build(BuildContext context) => Container(
    width: 146,
    margin: const EdgeInsetsDirectional.only(end: 12),
    child: AppCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              LayeredIcon(icon: icon, color: color),
              const SizedBox(width: 8),
              Expanded(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(
                    '${files.length}',
                    style: AppText.cardTitle.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 4),
              _Previews(files: files),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            label,
            style: AppText.cardTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    ),
  );
}

class _Previews extends StatelessWidget {
  final List<LifeItem> files;
  const _Previews({required this.files});

  @override
  Widget build(BuildContext context) {
    final images = files.map((file) => file.imagePath).nonNulls.take(2).indexed;
    if (images.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      width: 38,
      height: 28,
      child: Stack(
        children: [
          for (final (index, path) in images.toList().reversed)
            PositionedDirectional(
              end: index * 10,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Image.file(
                  File(path),
                  width: 28,
                  height: 28,
                  cacheWidth: 120,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _FileCard extends StatelessWidget {
  final LifeItem item;
  const _FileCard(this.item);

  @override
  Widget build(BuildContext context) => AppCard(
    padding: const EdgeInsets.all(8),
    onTap: () => openItem(context, item),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(17),
            child: Stack(
              fit: StackFit.expand,
              children: [
                switch (item.imagePath) {
                  null => _page(),
                  final path => Image.file(
                    File(path),
                    cacheWidth: 480,
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) => _page(),
                  ),
                },
                if (item.important)
                  PositionedDirectional(
                    top: 8,
                    end: 8,
                    child: CircleAvatar(
                      radius: 14,
                      backgroundColor: AppColors.surface,
                      child: Icon(
                        Symbols.bookmark_rounded,
                        fill: 1,
                        size: 16,
                        color: AppColors.accentSoft,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 9, 6, 4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.title,
                style: AppText.cardTitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(
                '${itemTypeLabel(context, item.type)} · ${Fmt.relative(item.createdAt)}',
                style: AppText.caption,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _page() {
    final color = ItemTypeBadge.color(item.type);
    final text = item.content.trim();
    return Container(
      color: color.withValues(alpha: 0.12),
      padding: EdgeInsetsDirectional.fromSTEB(
        13,
        13,
        item.important && text.isNotEmpty ? 38 : 13,
        13,
      ),
      child: text.isEmpty
          ? Icon(ItemTypeBadge.icon(item.type), size: 34, color: color)
          : Text(
              text,
              textScaler: TextScaler.noScaling,
              maxLines: 6,
              overflow: TextOverflow.fade,
              style: AppText.caption.copyWith(fontSize: 11, height: 1.45),
            ),
    );
  }
}
