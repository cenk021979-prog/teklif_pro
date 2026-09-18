import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/app_theme.dart';

class AppOperationAppBar extends StatelessWidget implements PreferredSizeWidget {
  final String title;
  final String? parentTitle;
  final String parentRoute;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;
  final VoidCallback? onBack;
  final bool showHomeAction;

  const AppOperationAppBar({
    super.key,
    required this.title,
    this.parentTitle = 'Panel',
    this.parentRoute = '/panel',
    this.actions,
    this.bottom,
    this.onBack,
    this.showHomeAction = true,
  });

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0.0));

  void _handleBack(BuildContext context) {
    if (onBack != null) {
      onBack!();
    } else if (context.canPop()) {
      context.pop();
    } else {
      context.go(parentRoute);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasParent = parentTitle != null && parentTitle!.isNotEmpty;
    final width = MediaQuery.sizeOf(context).width;
    final compact = width < 680;

    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded),
        tooltip: hasParent ? 'Geri ($parentTitle)' : 'Geri',
        onPressed: () => _handleBack(context),
      ),
      titleSpacing: 0,
      title: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (hasParent && !compact) ...[
            InkWell(
              onTap: () => context.go(parentRoute),
              borderRadius: BorderRadius.circular(6),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Text(
                  parentTitle!,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primary,
                  ),
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: AppTheme.textLight,
            ),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppTheme.textDark,
              ),
            ),
          ),
        ],
      ),
      actions: [
        if (showHomeAction && parentRoute != '/panel' && !compact)
          TextButton.icon(
            onPressed: () => context.go('/panel'),
            icon: const Icon(Icons.grid_view_rounded, size: 16),
            label: const Text('Ana Panel'),
            style: TextButton.styleFrom(
              foregroundColor: AppTheme.textMedium,
              textStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          )
        else if (showHomeAction && !compact)
          FilledButton.tonalIcon(
            onPressed: () => context.go('/panel'),
            icon: const Icon(Icons.grid_view_rounded, size: 16),
            label: const Text('Ana Panel'),
            style: FilledButton.styleFrom(
              foregroundColor: AppTheme.primary,
              backgroundColor: AppTheme.primary.withValues(alpha: 0.08),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              minimumSize: const Size(0, 36),
              textStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        if (actions != null) ...actions!,
        Builder(
          builder: (ctx) {
            final scaffold = Scaffold.maybeOf(ctx);
            if (scaffold == null) return const SizedBox.shrink();
            final hasEnd = scaffold.hasEndDrawer;
            final hasStart = scaffold.hasDrawer;
            if (!hasEnd && !hasStart) return const SizedBox.shrink();

            return IconButton(
              icon: const Icon(Icons.menu_rounded),
              tooltip: 'Menü',
              onPressed: () {
                if (hasEnd) {
                  scaffold.openEndDrawer();
                } else if (hasStart) {
                  scaffold.openDrawer();
                }
              },
            );
          },
        ),
        const SizedBox(width: 8),
      ],
      bottom: bottom,
    );
  }
}
