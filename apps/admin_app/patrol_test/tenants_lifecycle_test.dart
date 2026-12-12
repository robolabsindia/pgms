import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patrol/patrol.dart';

import 'patrol_support.dart';

/// AT-03: Tenants search/filters, 3-step onboarding wizard, and Tenant Detail cards.
void main() {
  patrolTest(
    'AT-03: filters tenants, onboards new tenant via 3-step wizard, inspects tenant detail',
    ($) async {
      await launchAdminApp($);
      await signInAsOwner($);
      await selectPropertyScope($, 'Sunrise Residency');

      // 1. Open Tenants tab, verify seeded resident and filters.
      await openPrimaryTab($, 'Tenants');
      expect($('Tenants'), findsWidgets);
      expect($('Aarav Sharma'), findsOneWidget);

      await $(
        find.ancestor(
          of: find.text('Active'),
          matching: find.byType(ChoiceChip),
        ),
      ).tap();
      await $.pumpAndSettle();
      expect($('Aarav Sharma'), findsOneWidget);

      // 2. Run 3-step onboarding wizard (Step 1 -> Step 2 -> Step 3).
      final tag = uniqueTag();
      final tenantName = 'Patrol Resident $tag';
      final tenantEmail = 'patrol.$tag@example.com';

      await $('Onboard').tap();
      await $.pumpAndSettle();
      expect($('Tenant details'), findsOneWidget);

      await enterLabeledField($, 'Full name', tenantName);
      await enterLabeledField($, 'Email', tenantEmail);
      await dismissKeyboard($);
      await $('Continue').tap();
      await $.pumpAndSettle();

      expect($('KYC & emergency'), findsOneWidget);
      await $(find.text('Continue').hitTestable()).tap();
      await $.pumpAndSettle();

      expect($('Assign a bed'), findsOneWidget);
      if ($(DropdownButtonFormField<String>).exists) {
        await $(DropdownButtonFormField<String>).tap();
        await $.pumpAndSettle();
        await $(RegExp(r'^Room .+ · Bed ')).first.tap();
        await $.pumpAndSettle();
        await dismissKeyboard($);
      }
      await $('Finish').tap();
      await $.pumpAndSettle();

      await $.scrollUntilVisible(finder: $(tenantName));
      expect($(tenantName), findsOneWidget);

      // 3. Open seeded active resident detail and check tenancy + finance cards.
      await scrollUpTo($, find.text('Aarav Sharma'));
      await $('Aarav Sharma').tap();
      await $.pumpAndSettle();

      expect($('Tenancy'), findsOneWidget);
      expect($('Check out'), findsOneWidget);
      expect($('Transfer'), findsOneWidget);
      expect($('Notice'), findsOneWidget);

      await $.scrollUntilVisible(finder: $('Rent agreement'));
      expect($('Rent agreement'), findsOneWidget);
      await $.scrollUntilVisible(finder: $('Security deposit'));
      expect($('Security deposit'), findsOneWidget);

      await navigateBack($);
    },
  );
}
