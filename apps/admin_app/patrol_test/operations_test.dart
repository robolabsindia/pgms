import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:patrol/patrol.dart';

import 'patrol_support.dart';

/// AT-05: Operations — Tickets, Visitors, Notices, Meal Planner & Staff Attendance.
void main() {
  patrolTest(
    'AT-05: verifies tickets, visitors, notices, meal planner and staff attendance',
    ($) async {
      await launchAdminApp($);
      await signInAsOwner($);
      await selectPropertyScope($, 'Sunrise Residency');

      // 1. Maintenance tickets: open seeded ticket & post a comment.
      await openMoreEntry($, 'Maintenance tickets');
      expect($('Tickets'), findsOneWidget);
      expect($('Leaking tap in bathroom'), findsOneWidget);

      await $('Leaking tap in bathroom').tap();
      await $.pumpAndSettle();
      expect($('Update status'), findsOneWidget);
      expect($('Work log'), findsOneWidget);

      final commentText = 'Patrol verified ${uniqueTag()}';
      await enterHintedField($, 'Add a comment…', commentText);
      await dismissKeyboard($);
      await $.scrollUntilVisible(finder: $('Post'));
      await $('Post').tap();
      await $.pumpAndSettle();
      await $.scrollUntilVisible(finder: $(commentText));
      expect($(commentText), findsOneWidget);

      await navigateBack($);
      await navigateBack($);

      // 2. Visitors: walk-in check-in + check-out from detail.
      await openMoreEntry($, 'Visitors');
      expect($('Visitors'), findsWidgets);

      final visitorName = 'Patrol Guest ${uniqueTag()}';
      await $('Check in').tap();
      await $.pumpAndSettle();
      expect($('Check in a visitor'), findsOneWidget);

      await enterLabeledField($, 'Visitor name *', visitorName);
      await enterLabeledField($, 'Purpose', 'Automated verification');
      await dismissKeyboard($);
      await $('Check in now').tap();
      await $.pumpAndSettle();

      await $.scrollUntilVisible(finder: $(visitorName));
      expect($(visitorName), findsOneWidget);
      await $(visitorName).tap();
      await $.pumpAndSettle();

      expect($('Activity'), findsOneWidget);
      await $('Check out').tap();
      await $.pumpAndSettle();
      await $(find.text('Check out').last).tap();
      await $.pumpAndSettle();

      await navigateBack($);
      await navigateBack($);

      // 3. Notices: create & publish a notice.
      await openMoreEntry($, 'Notice board');
      expect($('Notice board'), findsWidgets);

      final noticeTitle = 'Patrol Notice ${uniqueTag()}';
      await $('New notice').tap();
      await $.pumpAndSettle();
      await enterLabeledField($, 'Title', noticeTitle);
      await enterLabeledField($, 'Message', 'Patrol test announcement body.');
      await dismissKeyboard($);
      await $('Publish notice').tap();
      await $.pumpAndSettle();
      expect($(noticeTitle), findsOneWidget);

      await navigateBack($);

      // 4. Meal planner: check seeded RSVP roster + add meal on a free future day.
      await openMoreEntry($, 'Meal planner');
      expect($('Meal planner'), findsWidgets);
      expect($('Masala dosa & coconut chutney'), findsOneWidget);

      await $('Who is coming').first.tap();
      await $.pumpAndSettle();
      await $.tester.tapAt(const Offset(10, 40));
      await $.pumpAndSettle();

      // Step forward until we reach an empty day (seeded slots occupy today & tomorrow).
      for (var i = 0; i < 6 && !$('Nothing planned').exists; i++) {
        await $(find.byTooltip('Next day')).tap();
        await $.pumpAndSettle();
      }

      final mealTitle = 'Patrol Lunch ${uniqueTag()}';
      await $('Add meal').tap();
      await $.pumpAndSettle();
      await enterLabeledField($, 'Title', mealTitle);
      await enterLabeledField($, 'Menu', 'Jeera rice, dal tadka, curd');
      await dismissKeyboard($);
      await $('Publish meal').tap();
      await $.pumpAndSettle();
      expect($(mealTitle), findsOneWidget);

      await navigateBack($);

      // 5. Staff & attendance: verify seeded staff & toggle attendance chip.
      await openMoreEntry($, 'Staff & attendance');
      expect($('Staff'), findsOneWidget);
      expect($('Active team'), findsOneWidget);
      expect($('Monthly payroll'), findsOneWidget);
      expect($('Lakshmi Devi'), findsOneWidget);

      final presentChip = find.ancestor(
        of: find.text('Present'),
        matching: find.byType(ChoiceChip),
      );
      await $.scrollUntilVisible(finder: presentChip.first);
      await $(presentChip.first).tap();
      await $.pumpAndSettle();
      expect($.tester.takeException(), isNull);

      await navigateBack($);
    },
  );
}
