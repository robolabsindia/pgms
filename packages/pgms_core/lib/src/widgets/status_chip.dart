import 'package:material_ui/material_ui.dart';

import '../theme/design_tokens.dart';

/// Small pill used for statuses across both apps.
class StatusChip extends StatelessWidget {
  const StatusChip({
    super.key,
    required this.label,
    this.color,
    this.icon,
    this.dense = false,
  });

  final String label;
  final Color? color;
  final IconData? icon;
  final bool dense;

  static Color colorFor(String status, ColorScheme scheme) => switch (status) {
        'paid' ||
        'resolved' ||
        'present' ||
        'active' ||
        'vacant' =>
          scheme.brightness == Brightness.dark
              ? AppColors.darkSuccess
              : AppColors.lightSuccess,
        'partial' ||
        'in_progress' ||
        'leave' ||
        'maintenance' =>
          scheme.brightness == Brightness.dark
              ? AppColors.darkWarning
              : AppColors.lightWarning,
        'overdue' || 'urgent' || 'absent' => scheme.error,
        'open' || 'issued' => scheme.primary,
        'void' || 'closed' || 'ended' => scheme.outline,
        _ => scheme.primary,
      };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantic = AppSemanticColors.of(context);
    final key = label.toLowerCase();
    final tint = color ??
        switch (key) {
          'paid' || 'resolved' || 'present' || 'active' || 'vacant' => semantic.success,
          'partial' || 'in_progress' || 'leave' || 'maintenance' => semantic.warning,
          'overdue' || 'urgent' || 'absent' => scheme.error,
          'open' || 'issued' => scheme.primary,
          'void' || 'closed' || 'ended' => scheme.outline,
          _ => scheme.primary,
        };
    final baseStyle = dense ? theme.textTheme.labelSmall : theme.textTheme.labelMedium;

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: dense ? AppSpacing.s8 : 10,
        vertical: dense ? 3 : 5,
      ),
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.14),
        borderRadius: AppShapes.borderSmall,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: dense ? 12 : 14, color: tint),
            const SizedBox(width: AppSpacing.s4),
          ],
          Text(
            label,
            style: (baseStyle ?? const TextStyle()).copyWith(
              color: tint,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.1,
            ),
          ),
        ],
      ),
    );
  }
}
