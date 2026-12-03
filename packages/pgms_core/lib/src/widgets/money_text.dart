import 'package:material_ui/material_ui.dart';

import '../utils/formatters.dart';

/// Money text with tabular figures so columns line up.
class MoneyText extends StatelessWidget {
  const MoneyText(
    this.amount, {
    super.key,
    this.style,
    this.compact = false,
    this.color,
    this.showSign = false,
  });

  final num amount;
  final TextStyle? style;
  final bool compact;
  final Color? color;
  final bool showSign;

  @override
  Widget build(BuildContext context) {
    final base = style ?? Theme.of(context).textTheme.titleMedium ?? const TextStyle();
    final prefix = showSign && amount > 0 ? '+' : '';
    return Text(
      '$prefix${inr(amount, compact: compact)}',
      style: base.copyWith(
        color: color,
        fontFeatures: const [FontFeature.tabularFigures()],
        fontWeight: base.fontWeight ?? FontWeight.w600,
      ),
    );
  }
}
