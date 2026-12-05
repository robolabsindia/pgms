import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';

import 'patrol_support.dart';

/// AT-02: Portfolio setup — Properties, Buildings, Rooms & Live Bed Map.
void main() {
  patrolTest(
    'AT-02: views rooms, refreshes cleanly, creates room + bed, checks properties & buildings',
    ($) async {
      await launchAdminApp($);
      await signInAsOwner($);
      await selectPropertyScope($, 'Sunrise Residency');

      // 1. Rooms & beds tab + refresh check.
      await openPrimaryTab($, 'Rooms');
      expect($('Rooms & beds'), findsOneWidget);
      expect($('Room 101'), findsOneWidget);

      await $(find.byTooltip('Refresh')).tap();
      await $.pumpAndSettle();
      expect($.tester.takeException(), isNull);

      // 2. Create a new room with 2 auto-generated beds.
      final suffix = uniqueTag().substring(3);
      final roomNum = 'E$suffix';
      await $(find.byTooltip('Add room')).tap();
      await $.pumpAndSettle();

      await enterLabeledField($, 'Room number', roomNum);
      await enterLabeledField($, 'Floor', '3');
      await enterLabeledField($, 'Base rent', '11500');
      await enterLabeledField($, 'Beds', '2');
      await $('Create room').tap();
      await $.pumpAndSettle();

      await $.scrollUntilVisible(finder: $('Room $roomNum'));
      expect($('Room $roomNum'), findsOneWidget);
      expect($('$roomNum-A'), findsOneWidget);
      expect($('$roomNum-B'), findsOneWidget);

      // 3. Add a third bed using the + Bed action.
      await $('Bed').last.tap();
      await $.pumpAndSettle();
      await $('Add').tap();
      await $.pumpAndSettle();
      expect($('$roomNum-C'), findsOneWidget);

      // 4. Properties & Buildings screens under More.
      await openMoreEntry($, 'Properties');
      expect($('Properties'), findsOneWidget);
      expect($('Sunrise Residency'), findsWidgets);

      await $(find.byTooltip('Actions')).first.tap();
      await $.pumpAndSettle();
      await $('Manage buildings').tap();
      await $.pumpAndSettle();

      expect($('Buildings'), findsWidgets);
      expect($('Sunrise Block A'), findsOneWidget);

      await navigateBack($);
      await navigateBack($);
    },
  );
}
