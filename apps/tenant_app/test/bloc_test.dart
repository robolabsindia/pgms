import 'package:flutter_test/flutter_test.dart';
import 'package:tenant_app/blocs/inbox_bloc.dart';
import 'package:tenant_app/blocs/my_visitors_bloc.dart';
import 'package:tenant_app/blocs/pay_rent_bloc.dart';
import 'package:tenant_app/blocs/resident_bloc.dart';
import 'package:tenant_app/blocs/ticket_form_bloc.dart';

import 'support/fake_api.dart';

void main() {
  group('InboxBloc', () {
    test('loads inbox items, unread count, filters and marks read', () async {
      final services = fakeServices({
        ...residentRoutes(
          notifications: [
            notificationJson(id: 'n1', title: 'Rent due'),
          ],
          unread: 1,
        ),
        'POST /me/notifications/n1/read': {'ok': true},
        'POST /me/notifications/read-all': {'marked': 1},
      });
      final bloc = InboxBloc(services.notifications);
      addTearDown(bloc.close);

      bloc.add(const InboxLoadRequested());
      final loaded = await bloc.stream.firstWhere((s) => s.status == InboxStatus.loaded);
      expect(loaded.items, hasLength(1));
      expect(loaded.unreadCount, 1);

      bloc.add(const InboxAllReadRequested());
      final cleared = await bloc.stream.firstWhere((s) => s.feedback == 'Cleared 1');
      expect(cleared.feedbackIsError, isFalse);

      bloc.add(const InboxReset());
      final reset = await bloc.stream.firstWhere((s) => s.status == InboxStatus.initial);
      expect(reset.items, isEmpty);
      expect(reset.unreadCount, 0);
    });
  });

  group('MyVisitorsBloc', () {
    test('loads resident room visitors and resets cleanly', () async {
      final services = fakeServices({
        'GET /me/visitors': [
          {
            'id': 'v1',
            'org_id': 'org1',
            'property_id': 'p1',
            'full_name': 'Kiran Rao',
            'visitor_type': 'friend',
            'status': 'checked_in',
            'created_at': '2026-01-01T10:00:00',
          },
        ],
      });
      final bloc = MyVisitorsBloc(services.visitors);
      addTearDown(bloc.close);

      bloc.add(const MyVisitorsLoadRequested());
      final loaded =
          await bloc.stream.firstWhere((s) => s.status == MyVisitorsStatus.loaded);
      expect(loaded.visitors.single.fullName, 'Kiran Rao');

      bloc.add(const MyVisitorsReset());
      final reset =
          await bloc.stream.firstWhere((s) => s.status == MyVisitorsStatus.initial);
      expect(reset.visitors, isEmpty);
    });
  });

  group('PayRentBloc', () {
    test('executes checkout and emits receipt result', () async {
      final services = fakeServices({
        'POST /payments/checkout': {
          'receipt_number': 'RCPT-2026-0001',
          'invoice': invoiceJson(id: 'inv1', total: 14000, paid: 14000, status: 'paid'),
          'payment': {
            'id': 'pay1',
            'invoice_id': 'inv1',
            'tenant_id': 'u1',
            'amount': 14000.0,
            'method': 'upi',
            'reference': 'MOCK-1',
            'paid_at': '2026-01-05T12:00:00',
          },
        },
      });
      final bloc = PayRentBloc(services.billing);
      addTearDown(bloc.close);

      bloc.add(const PayRentSubmitted(
        invoiceId: 'inv1',
        amount: 14000,
        method: 'upi',
      ));
      final done = await bloc.stream.firstWhere(
        (s) => s.status == PayRentStatus.success || s.status == PayRentStatus.failure,
      );
      expect(done.status, PayRentStatus.success);
      expect(done.result?.receiptNumber, 'RCPT-2026-0001');
    });
  });

  group('TicketFormBloc', () {
    test('submits request and surfaces photo upload failure cleanly', () async {
      final services = fakeServices({
        'POST /tickets': {
          'id': 't1',
          'org_id': 'org1',
          'property_id': 'p1',
          'raised_by': 'u1',
          'title': 'Broken lock',
          'description': '',
          'category': 'general',
          'priority': 'normal',
          'status': 'open',
          'created_at': '2026-01-01T10:00:00',
        },
      });
      final bloc = TicketFormBloc(services.operations);
      addTearDown(bloc.close);

      bloc.add(const TicketSubmitted(
        propertyId: 'p1',
        title: 'Broken lock',
        description: '',
        category: 'general',
        priority: 'normal',
        photoPath: '/tmp/nonexistent.jpg',
      ));
      final done = await bloc.stream.firstWhere(
        (s) => s.status == TicketFormStatus.success || s.status == TicketFormStatus.failure,
      );
      expect(done.status, TicketFormStatus.success);
      expect(done.photoUploadFailed, isTrue);
    });
  });

  group('ResidentBloc actions & reset', () {
    test('submits meal RSVP, emits feedback, and resets on ResidentReset', () async {
      final services = fakeServices({
        ...residentRoutes(),
        'PUT /meals/m1/rsvp': {'ok': true},
        'DELETE /meals/m1/rsvp': {'ok': true},
      });
      final bloc = ResidentBloc(services);
      addTearDown(bloc.close);

      bloc.add(const ResidentLoadRequested());
      await bloc.stream.firstWhere((s) => s.status == ResidentStatus.ready);

      bloc.add(const ResidentMealRsvpSubmitted(mealId: 'm1', status: 'joining'));
      final rsvped = await bloc.stream
          .firstWhere((s) => s.feedback == 'See you at the table!');
      expect(rsvped.feedbackIsError, isFalse);

      bloc.add(const ResidentReset());
      final reset =
          await bloc.stream.firstWhere((s) => s.status == ResidentStatus.initial);
      expect(reset.snapshot, isNull);
    });
  });
}
