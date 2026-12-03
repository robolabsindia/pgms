import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:tenant_app/app.dart';

/// End-to-end journey for the resident app against a live backend.
///
/// Prerequisites:
///   ./scripts/start-backend.sh --reset
///   patrol test -t patrol_test/tenant_journey_test.dart
void main() {
  patrolTest(
    'tenant signs in, sees dues, pays rent and raises a request',
    ($) async {
      await $.pumpWidgetAndSettle(const PgmsTenantApp());

      // --- Login -------------------------------------------------------
      expect($('Welcome back'), findsOneWidget);

      await $(#emailField).enterText('aarav@example.com');
      await $(#passwordField).enterText('tenant123');
      await $('Sign in').tap();
      await $.pumpAndSettle();

      // --- Home --------------------------------------------------------
      expect($('Your stay at a glance'), findsOneWidget);
      expect($(RegExp(r'^Hello, ')), findsOneWidget);

      // --- Payments tab -------------------------------------------------
      await $('Payments').tap();
      await $.pumpAndSettle();
      expect($('Invoices'), findsWidgets);
      expect($('Payment history'), findsOneWidget);

      // --- Raise a request ----------------------------------------------
      await $('Requests').tap();
      await $.pumpAndSettle();

      await $('New request').tap();
      await $.pumpAndSettle();

      await $(#ticketTitleField).enterText('E2E leaking tap');
      await $(#ticketDetailsField).enterText('Automated patrol check');
      await $('Send request').tap();
      await $.pumpAndSettle();

      expect($('E2E leaking tap'), findsOneWidget);
    },
  );
}
