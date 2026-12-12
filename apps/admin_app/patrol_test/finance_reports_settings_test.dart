import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import 'patrol_support.dart';

/// AT-06: Finance (Expenses, Summary, Utilities, Assets), Reports, Inbox, Activity Log, Settings & Sign Out.
void main() {
  patrolTest(
    'AT-06: verifies expenses, utilities, assets, 3-tab reports, inbox, activity log, settings & logout',
    ($) async {
      await launchAdminApp($);
      await signInAsOwner($);
      await selectPropertyScope($, 'Sunrise Residency');

      // 1. Expenses + Expense summary.
      await openMoreEntry($, 'Expenses');
      expect($('Expenses'), findsWidgets);

      final expDesc = 'Patrol plumbing ${uniqueTag()}';
      await $('Add expense').tap();
      await $.pumpAndSettle();
      await enterLabeledField($, 'Amount', '350');
      await enterLabeledField($, 'Description', expDesc);
      await $('Save expense').tap();
      await $.pumpAndSettle();
      expect($(expDesc), findsOneWidget);

      await $(find.byTooltip('Summary')).tap();
      await $.pumpAndSettle();
      expect($('Expense summary'), findsOneWidget);
      expect($('Income vs expenses'), findsOneWidget);

      await navigateBack($);
      await navigateBack($);

      // 2. Utilities meter reading.
      await openMoreEntry($, 'Utilities');
      expect($('Utilities'), findsWidgets);
      final uniqueUnits = '2${uniqueTag().substring(3)}';
      await $('Add reading').tap();
      await $.pumpAndSettle();
      await enterLabeledField($, 'Units', uniqueUnits);
      await enterLabeledField($, 'Rate / unit', '9');
      await dismissKeyboard($);
      await $('Save reading').tap();
      await $.pumpAndSettle();
      expect($('$uniqueUnits.0 units @ ₹9'), findsOneWidget);

      await navigateBack($);

      // 3. Assets register.
      await openMoreEntry($, 'Assets');
      expect($('Assets'), findsWidgets);
      final assetName = 'Patrol Chair ${uniqueTag()}';
      await $('Add asset').tap();
      await $.pumpAndSettle();
      await enterLabeledField($, 'Name', assetName);
      await enterLabeledField($, 'Unit value', '4500');
      await dismissKeyboard($);
      await $('Save asset').tap();
      await $.pumpAndSettle();
      expect($('$assetName × 1'), findsOneWidget);

      await navigateBack($);

      // 4. Deep-dive 3-tab Reports.
      await openMoreEntry($, 'Reports');
      expect($('Reports'), findsWidgets);
      expect($('Occupancy'), findsWidgets);

      await $('Collections').tap();
      await $.pumpAndSettle();
      expect($('Collection trend'), findsOneWidget);

      await $('Residents').tap();
      await $.pumpAndSettle();
      expect($('Resident snapshot'), findsOneWidget);

      await navigateBack($);

      // 5. My inbox & Activity log.
      await openMoreEntry($, 'My inbox');
      expect($('My inbox'), findsOneWidget);
      await navigateBack($);

      await openMoreEntry($, 'Activity log');
      expect($('Activity log'), findsWidgets);
      await $('Created').tap();
      await $.pumpAndSettle();
      expect($.tester.takeException(), isNull);
      await navigateBack($);

      // 6. App settings & confirmed Sign out.
      await openMoreEntry($, 'App settings');
      expect($('Settings'), findsOneWidget);
      expect($('Active sessions'), findsOneWidget);
      expect($('Ravi Menon'), findsOneWidget);
      await navigateBack($);

      await $.scrollUntilVisible(finder: $('Sign out'));
      await $('Sign out').tap();
      await $.pumpAndSettle();
      await $(find.text('Sign out').last).tap();
      await $.pumpAndSettle();

      expect($('Sign in'), findsOneWidget);
    },
  );
}
