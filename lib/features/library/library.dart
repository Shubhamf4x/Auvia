import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/l10n.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/app_state.dart';
import '../../data/scope.dart';
import '../../widgets/common.dart';

class LibraryScreen extends StatelessWidget {
  final bool embedded;
  const LibraryScreen({super.key, this.embedded = false});

  @override
  Widget build(BuildContext context) {
    return StateRefresher(
      builder: (context, state) {
        final body = SafeArea(
          bottom: false,
          child: ListView(
            padding: EdgeInsets.fromLTRB(20, 8, 20, bottomInset(context)),
            children: [
              if (embedded)
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 14, 4, 18),
                  child: Text(t(context, 'library'), style: AppText.display),
                )
              else ...[
                TopBar(title: t(context, 'library'), showProfile: false),
                const SizedBox(height: 14),
              ],
              GlassRow(
                icon: Symbols.search_rounded,
                label: t(context, 'searchEverything'),
                muted: true,
                onTap: () => Navigator.pushNamed(context, '/search'),
              ),

              Row(
                children: [
                  Expanded(child: SectionHeader(t(context, 'categories'))),
                  CircleButton(
                    icon: Symbols.add_rounded,
                    solid: true,
                    size: 44,
                    tooltip: t(context, 'newCategory'),
                    onTap: () => _newCategoryDialog(context, state),
                  ),
                ],
              ),
              GridView(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  mainAxisExtent:
                      114 + MediaQuery.textScalerOf(context).scale(26),
                ),
                children: [
                  if (!state.isCategoryHidden('screenshot'))
                    _category(
                      context,
                      state,
                      ItemType.screenshot,
                      state.countType(ItemType.screenshot),
                    ),
                  if (!state.isCategoryHidden('document'))
                    _category(
                      context,
                      state,
                      ItemType.document,
                      state.countType(ItemType.document),
                    ),
                  if (!state.isCategoryHidden('note'))
                    _category(
                      context,
                      state,
                      ItemType.note,
                      state.countType(ItemType.note),
                    ),
                  if (!state.isCategoryHidden('receipt'))
                    _category(
                      context,
                      state,
                      ItemType.receipt,
                      state.countType(ItemType.receipt),
                    ),
                  if (!state.isCategoryHidden('ticket'))
                    _category(
                      context,
                      state,
                      ItemType.ticket,
                      state.countType(ItemType.ticket),
                    ),
                  ...state.customCategories.map(
                    (name) => _customCategory(context, state, name),
                  ),
                ],
              ),
            ],
          ),
        );
        return embedded ? body : GlowScaffold(body: body);
      },
    );
  }

  Widget _category(
    BuildContext context,
    AppState state,
    ItemType type,
    int count,
  ) {
    final icon = ItemTypeBadge.icon(type);
    final color = ItemTypeBadge.color(type);
    final label = itemTypePlural(context, type);

    return _tile(
      icon: icon,
      color: color,
      label: label,
      count: count,
      onTap: () => Navigator.pushNamed(context, '/category', arguments: type),
      onLongPress: () =>
          _confirmDeleteCategory(context, state, label, type.name),
    );
  }

  Widget _tile({
    required IconData icon,
    required Color color,
    required String label,
    required int count,
    required VoidCallback onTap,
    required VoidCallback onLongPress,
  }) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      onTap: onTap,
      onLongPress: onLongPress,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconDisc(icon: icon, color: color, size: 48),
          Padding(
            padding: const EdgeInsets.only(left: 2),
            child: CountedLabel(
              label,
              count,
              AppText.cardTitle.copyWith(fontSize: 16.5),
            ),
          ),
        ],
      ),
    );
  }

  void _confirmDeleteCategory(
    BuildContext context,
    AppState state,
    String label,
    String key,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(label, style: AppText.sectionHeading),
        content: Text(t(context, 'discard'), style: AppText.body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t(context, 'cancel')),
          ),
          TextButton(
            onPressed: () {
              state.hideCategory(key);
              Navigator.pop(ctx);
            },
            child: Text(
              t(context, 'discard'),
              style: TextStyle(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
  }

  Widget _customCategory(BuildContext context, AppState state, String name) {
    return _tile(
      icon: Symbols.folder_special_rounded,
      color: AppColors.accentSoft,
      label: name,
      count: state.countCustomCategory(name),
      onTap: () => Navigator.pushNamed(
        context,
        '/category',
        arguments: '__custom:$name',
      ),
      onLongPress: () => _confirmRemoveCategory(context, state, name),
    );
  }

  Future<void> _newCategoryDialog(BuildContext context, AppState state) async {
    final ctrl = TextEditingController();
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(t(context, 'categories'), style: AppText.sectionHeading),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          style: AppText.bodyStrong,
          decoration: InputDecoration(hintText: 'Travel, Work, Ideas...'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t(context, 'cancel')),
          ),
          TextButton(
            onPressed: () {
              state.addCustomCategory(ctrl.text);
              Navigator.pop(ctx);
            },
            child: Text(t(context, 'save')),
          ),
        ],
      ),
    );
  }

  void _confirmRemoveCategory(
    BuildContext context,
    AppState state,
    String name,
  ) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: Text(name, style: AppText.sectionHeading),
        content: Text(t(context, 'discard'), style: AppText.body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t(context, 'cancel')),
          ),
          TextButton(
            onPressed: () {
              state.removeCustomCategory(name);
              Navigator.pop(ctx);
            },
            child: Text(
              t(context, 'discard'),
              style: TextStyle(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
  }
}
