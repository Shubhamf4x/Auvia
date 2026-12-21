import 'package:flutter/material.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../../core/l10n.dart';
import '../../data/scope.dart';
import '../../widgets/common.dart';
import '../library/item_detail.dart';

class RecentScreen extends StatelessWidget {
  const RecentScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return StateRefresher(
      builder: (context, state) {
        final items = state.recentItems;
        return GlowScaffold(
          body: SafeArea(
            bottom: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
              children: [
                TopBar(title: t(context, 'recentActivity'), showProfile: false),
                const SizedBox(height: 10),
                if (items.isEmpty)
                  EmptyState(
                    icon: Symbols.auto_awesome_rounded,
                    title: t(context, 'noActivityYet'),
                    message: t(context, 'noActivityHint'),
                  )
                else
                  ...items.map(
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
          ),
        );
      },
    );
  }
}
