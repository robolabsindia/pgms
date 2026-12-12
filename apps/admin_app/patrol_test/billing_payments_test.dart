import 'package:admin_app/widgets/admin_app_bar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patrol/patrol.dart';

import 'patrol_support.dart';

/// AT-04: Billing summary, status chips, Invoice Detail, UPI QR, Payment, Receipt & Rent Rules.
void main() {
  patrolTest(
    'AT-04: filters invoices, records partial payment, inspects UPI QR, receipt & rent rules',
    ($) async {
      await launchAdminApp($);
      await signInAsOwner($);
      await selectPropertyScope($, 'Sunrise Residency');

      // 1. Open Billing tab and verify totals + status filter chips.
      await openPrimaryTab($, 'Billing');
      expect($('Billing'), findsWidgets);
      expect($('Billed'), findsOneWidget);
      expect($('Collected'), findsOneWidget);
      expect($('Outstanding'), findsOneWidget);

      Future<void> tapBillingChip(String label, {bool dragLeftFirst = false}) async {
        final chip = find.ancestor(
          of: find.text(label),
          matching: find.byType(FilterChip),
        );
        final strip = find.descendant(
          of: find.byType(AdminAppBar),
          matching: find.byType(Scrollable),
        );
        if (chip.evaluate().isEmpty) {
          await $.tester.drag(
            strip,
            Offset(dragLeftFirst ? -300 : 400, 0),
          );
          await $.pumpAndSettle();
        }
        await $.tester.ensureVisible(chip);
        await $.pumpAndSettle();
        await $(chip).tap();
        await $.pumpAndSettle();
      }

      await tapBillingChip('Paid', dragLeftFirst: true);
      await tapBillingChip('Partial');

      // Switch to Issued or All to locate a payable invoice.
      await tapBillingChip('Issued');
      if (!$(RefreshIndicator).$(InkWell).exists) {
        await tapBillingChip('All');
      }

      // 2. Open the first visible invoice tile inside the invoice list.
      await $(RefreshIndicator).$(InkWell).first.tap();
      await $.pumpAndSettle();
      expect($('Line items'), findsOneWidget);
      expect($('Payments'), findsOneWidget);

      // 3. If payable, exercise Scan to pay (UPI) + Record payment + Receipt.
      final upiBtn = $('Scan to pay (UPI)');
      if (upiBtn.exists) {
        await $.scrollUntilVisible(finder: upiBtn);
        await upiBtn.tap();
        await $.pumpAndSettle();
        expect($('Scan to pay'), findsOneWidget);

        // Dismiss bottom sheet cleanly.
        await $.tester.tapAt(const Offset(10, 40));
        await $.pumpAndSettle();

        final recordBtn = $(RegExp(r'^Record payment'));
        await $.scrollUntilVisible(finder: recordBtn);
        await recordBtn.tap();
        await $.pumpAndSettle();
        expect($('Record payment'), findsOneWidget);

        await enterLabeledField($, 'Amount', '500');
        await enterLabeledField($, 'Reference (optional)', 'PATROL-${uniqueTag()}');
        await dismissKeyboard($);
        await $('Save payment').tap();
        await $.pumpAndSettle();
      }

      // 4. Open payment receipt sheet if a Receipt button exists.
      final receiptIcon = find.byTooltip('Receipt');
      if (receiptIcon.evaluate().isNotEmpty) {
        await $.scrollUntilVisible(finder: receiptIcon.first);
        await $(receiptIcon.first).tap();
        await $.pumpAndSettle();
        expect($('Payment receipt'), findsOneWidget);
        expect($('Copy receipt text'), findsOneWidget);

        await $.tester.tapAt(const Offset(10, 40));
        await $.pumpAndSettle();
      }

      await navigateBack($);

      // 5. Open Rent rules from the Billing actions menu.
      await $(find.byTooltip('Billing actions')).tap();
      await $.pumpAndSettle();
      await $('Rent rules').tap();
      await $.pumpAndSettle();

      expect($('Rent rules'), findsOneWidget);
      expect($('Property default'), findsOneWidget);

      await navigateBack($);
    },
  );
}
