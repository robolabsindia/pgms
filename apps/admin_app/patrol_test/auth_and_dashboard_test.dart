import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import 'patrol_support.dart';

/// AT-01: Owner authentication, Dashboard KPIs/charts, refresh, and property scope.
void main() {
  patrolTest(
    'AT-01: validates login, signs in as owner, verifies dashboard & property scope',
    ($) async {
      await launchAdminApp($);

      // Verify empty form validators before authenticating.
      if ($('Sign in').exists) {
        await $('Sign in').tap();
        await $.pumpAndSettle();
        expect($('Enter your email'), findsOneWidget);
      }

      await signInAsOwner($);

      // Dashboard cards & trends.
      await $.scrollUntilVisible(finder: $('Occupancy trend'));
      expect($('Occupancy trend'), findsOneWidget);
      await $.scrollUntilVisible(finder: $('Revenue trend'));
      expect($('Revenue trend'), findsOneWidget);
      await $.scrollUntilVisible(finder: $('Revenue forecast'));
      expect($('Revenue forecast'), findsOneWidget);
      await $.scrollUntilVisible(finder: $('Outstanding dues'));
      expect($('Outstanding dues'), findsOneWidget);

      // Scroll back to top and trigger header Refresh.
      await scrollUpTo($, find.text('Dashboard'));
      await $(find.byTooltip('Refresh')).tap();
      await $.pumpAndSettle();
      expect($.tester.takeException(), isNull);

      // Property scope switcher across seeded properties + All properties.
      await selectPropertyScope($, 'Lakeview PG');
      expect($('Lakeview PG'), findsWidgets);

      await selectPropertyScope($, 'All properties');
      expect($('All properties'), findsWidgets);

      await selectPropertyScope($, 'Sunrise Residency');
      expect($('Sunrise Residency'), findsWidgets);
    },
  );
}
