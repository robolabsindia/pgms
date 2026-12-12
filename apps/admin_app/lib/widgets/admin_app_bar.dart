import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:material_ui/material_ui.dart';

import '../blocs/workspace_bloc.dart';

/// App bar shared by every admin screen: title plus the property switcher.
class AdminAppBar extends StatelessWidget implements PreferredSizeWidget {
  const AdminAppBar({
    super.key,
    required this.title,
    this.actions = const [],
    this.bottom,
    this.showPropertySwitcher = true,
  });

  final String title;
  final List<Widget> actions;
  final PreferredSizeWidget? bottom;
  final bool showPropertySwitcher;

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    return AppBar(
      title: Text(title),
      actions: [
        if (showPropertySwitcher) const PropertySwitcherButton(),
        ...actions,
        const SizedBox(width: 4),
      ],
      bottom: bottom,
    );
  }
}

/// Dropdown that scopes every screen to one property (or all of them).
class PropertySwitcherButton extends StatelessWidget {
  const PropertySwitcherButton({super.key});

  // PopupMenuButton skips onSelected when an item's value is null, so use a
  // sentinel string and map it back to `null` (all properties) on selection.
  static const _allPropertiesValue = '__all_properties__';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return BlocBuilder<WorkspaceBloc, WorkspaceState>(
      builder: (context, state) {
        return PopupMenuButton<String>(
          tooltip: 'Switch property',
          onSelected: (value) => context.read<WorkspaceBloc>().add(
                WorkspaceSelected(value == _allPropertiesValue ? null : value),
              ),
          itemBuilder: (context) => [
            const PopupMenuItem<String>(
              value: _allPropertiesValue,
              child: Text('All properties'),
            ),
            for (final property in state.properties)
              PopupMenuItem<String>(
                value: property.id,
                child: Text(property.name),
              ),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.apartment_rounded, size: 18),
                const SizedBox(width: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 120),
                  child: Text(
                    state.scopeLabel,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge,
                  ),
                ),
                const Icon(Icons.expand_more, size: 18),
              ],
            ),
          ),
        );
      },
    );
  }
}
