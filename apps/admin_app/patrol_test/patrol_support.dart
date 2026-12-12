import 'package:admin_app/app.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patrol/patrol.dart';

/// Shared helpers for PGMS Console (`admin_app`) Patrol E2E tests.
///
/// Requires a running seeded backend (`./scripts/start-backend.sh --reset`).
Future<void> launchAdminApp(PatrolIntegrationTester $) async {
  await $.pumpWidgetAndSettle(const PgmsAdminApp());
}

/// Ensures the owner (`owner@pgms.dev`) is signed in and landed on `Dashboard`.
Future<void> signInAsOwner(PatrolIntegrationTester $) async {
  await $.pumpAndSettle();

  if ($('Sign in').exists) {
    await $(TextFormField).at(0).enterText('owner@pgms.dev');
    await $(TextFormField).at(1).enterText('owner123');
    await $('Sign in').tap();
    await $.pumpAndSettle();
  }

  expect($('Dashboard'), findsWidgets);
}

/// Navigates to one of the primary bottom-bar / navigation-rail destinations.
Future<void> openPrimaryTab(PatrolIntegrationTester $, String label) async {
  await $(label).tap();
  await $.pumpAndSettle();
}

/// Opens an item inside the `More` hub, scrolling if needed.
Future<void> openMoreEntry(PatrolIntegrationTester $, String label) async {
  await openPrimaryTab($, 'More');
  await $.scrollUntilVisible(finder: $(label));
  await $(label).tap();
  await $.pumpAndSettle();
}

/// Enters text into a [TextField] or [TextFormField] identified by its `labelText`.
Future<void> enterLabeledField(
  PatrolIntegrationTester $,
  String label,
  String value,
) async {
  final finder = find.ancestor(
    of: find.text(label),
    matching: find.byType(TextField),
  );
  await $.scrollUntilVisible(finder: finder);
  await $(finder).enterText(value);
  await $.pumpAndSettle();
}

/// Enters text into a [TextField] identified by its `hintText`.
Future<void> enterHintedField(
  PatrolIntegrationTester $,
  String hint,
  String value,
) async {
  final finder = find.ancestor(
    of: find.text(hint),
    matching: find.byType(TextField),
  );
  await $.scrollUntilVisible(finder: finder);
  await $(finder).enterText(value);
  await $.pumpAndSettle();
}

/// Scrolls upward until [finder] is visible.
Future<void> scrollUpTo(PatrolIntegrationTester $, Finder finder) async {
  await $.scrollUntilVisible(
    finder: finder,
    scrollDirection: AxisDirection.up,
  );
}

/// Switches global property scope from the `AdminAppBar` dropdown.
Future<void> selectPropertyScope(
  PatrolIntegrationTester $,
  String propertyName,
) async {
  await $(find.byTooltip('Switch property')).tap();
  await $.pumpAndSettle();
  await $(propertyName).tap();
  await $.pumpAndSettle();
}

/// Navigates back via the AppBar Back button (works on Android and iOS).
Future<void> navigateBack(PatrolIntegrationTester $) async {
  final backButton = find.byType(BackButton);
  if (backButton.evaluate().isNotEmpty) {
    await $(backButton).tap();
  } else {
    await $(find.byTooltip('Back')).tap();
  }
  await $.pumpAndSettle();
}

/// Dismisses any open soft keyboard / text field focus so sheet/footer buttons
/// remain hit-testable.
Future<void> dismissKeyboard(PatrolIntegrationTester $) async {
  FocusManager.instance.primaryFocus?.unfocus();
  await $.pumpAndSettle();
}

/// Unique suffix so repeated Patrol runs do not collide with existing rows.
String uniqueTag() =>
    DateTime.now().millisecondsSinceEpoch.toString().substring(7);
