import 'package:admin_app/blocs/access_bloc.dart';
import 'package:admin_app/blocs/buildings_bloc.dart';
import 'package:admin_app/blocs/dashboard_bloc.dart';
import 'package:admin_app/blocs/mutation_status.dart';
import 'package:admin_app/blocs/properties_bloc.dart';
import 'package:admin_app/blocs/rooms_bloc.dart';
import 'package:admin_app/blocs/workspace_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_api.dart';

void main() {
  group('AccessBloc', () {
    test('loads permissions and enforces capability checks cleanly', () async {
      final services = fakeServices({
        'GET /permissions': myAccessJson(
          role: 'warden',
          permissions: ['maintenance.manage', 'visitors.manage'],
        ),
      });
      final bloc = AccessBloc(services.access);
      addTearDown(bloc.close);

      expect(bloc.state.can('staff.manage'), isTrue);

      bloc.add(const AccessLoadRequested());
      final loaded = await bloc.stream.firstWhere((s) => s.status == AccessStatus.loaded);
      expect(loaded.can('maintenance.manage'), isTrue);
      expect(loaded.can('staff.manage'), isFalse);

      bloc.add(const AccessReset());
      final reset = await bloc.stream.firstWhere((s) => s.status == AccessStatus.initial);
      expect(reset.access, isNull);
    });
  });

  group('WorkspaceBloc reset', () {
    test('clears loaded properties and selected scope on WorkspaceReset', () async {
      final services = fakeServices({
        'GET /properties': [propertyJson()],
      });
      final bloc = WorkspaceBloc(services);
      addTearDown(bloc.close);

      bloc.add(const WorkspaceLoadRequested());
      final loaded = await bloc.stream.firstWhere((s) => !s.loading);
      expect(loaded.properties, hasLength(1));
      expect(loaded.selectedId, 'p1');

      bloc.add(const WorkspaceReset());
      final reset = await bloc.stream.firstWhere((s) => s.properties.isEmpty);
      expect(reset.selectedId, isNull);
      expect(reset.loading, isFalse);
    });
  });

  group('DashboardBloc', () {
    test('loads dashboard analytics and preserves data during refresh', () async {
      final services = fakeServices({
        'GET /dashboard': {
          'kpis': {'total_beds': 10, 'occupied_beds': 7, 'vacant_beds': 3},
          'occupancy_trend': [],
          'revenue_trend': [],
          'revenue_forecast': [],
          'dues_aging': [],
          'churn_reasons': [],
          'property_breakdown': [],
        },
      });
      final bloc = DashboardBloc(services.dashboard);
      addTearDown(bloc.close);

      bloc.add(const DashboardLoadRequested(propertyId: 'p1'));
      final loaded = await bloc.stream.firstWhere((s) => s.status == DashboardStatus.loaded);
      expect(loaded.data?.kpis.totalBeds, 10);

      bloc.add(const DashboardLoadRequested(propertyId: 'p1', refresh: true));
      final refreshing = await bloc.stream.firstWhere((s) => s.refreshing);
      expect(refreshing.data?.kpis.totalBeds, 10);

      final done = await bloc.stream.firstWhere((s) => !s.refreshing);
      expect(done.status, DashboardStatus.loaded);
    });
  });

  group('RoomsBloc', () {
    test('loads rooms for scope and handles RoomSaved submission', () async {
      final services = fakeServices({
        'GET /properties/p1/rooms': [
          {
            'id': 'r1',
            'property_id': 'p1',
            'number': '101',
            'floor': 1,
            'room_type': 'shared',
            'occupancy_type': 'double',
            'max_occupants': 2,
            'status': 'active',
            'is_ac': false,
            'base_rent': 8000.0,
            'is_active': true,
            'beds': [],
          },
        ],
        'POST /properties/p1/rooms': {
          'id': 'r2',
          'property_id': 'p1',
          'number': '102',
          'floor': 1,
          'room_type': 'single',
          'occupancy_type': 'single',
          'max_occupants': 1,
          'status': 'active',
          'is_ac': true,
          'base_rent': 12000.0,
          'is_active': true,
          'beds': [],
        },
      });
      final bloc = RoomsBloc(services.properties);
      addTearDown(bloc.close);

      bloc.add(const RoomsScopeChanged('p1'));
      final loaded = await bloc.stream.firstWhere((s) => s.status == RoomsStatus.loaded);
      expect(loaded.rooms, hasLength(1));

      bloc.add(const RoomSaved(
        propertyId: 'p1',
        number: '102',
        floor: 1,
        roomType: 'single',
        isAc: true,
        baseRent: 12000,
        bedCount: 1,
      ));
      final saved = await bloc.stream.firstWhere(
        (s) => s.submitStatus == MutationStatus.success,
      );
      expect(saved.propertyId, 'p1');
    });
  });

  group('PropertiesBloc & BuildingsBloc', () {
    test('PropertiesBloc loads and filters properties', () async {
      final services = fakeServices({
        'GET /properties': [propertyJson()],
      });
      final bloc = PropertiesBloc(services.properties);
      addTearDown(bloc.close);

      bloc.add(const PropertiesLoadRequested());
      final loaded =
          await bloc.stream.firstWhere((s) => s.status == PropertiesStatus.loaded);
      expect(loaded.properties.single.name, 'Sunrise Stays');

      bloc.add(const PropertiesFilterChanged(propertyType: 'boys'));
      final filtered = await bloc.stream.firstWhere(
        (s) => s.status == PropertiesStatus.loaded && s.propertyType == 'boys',
      );
      expect(filtered.properties, hasLength(1));
    });

    test('BuildingsBloc loads buildings and availability totals', () async {
      final services = fakeServices({
        'GET /properties/p1/buildings': [
          {
            'id': 'bldg1',
            'property_id': 'p1',
            'name': 'Block A',
            'code': 'BLK-A',
            'floors': 2,
            'notes': '',
            'is_active': true,
            'rooms': 2,
            'beds': {'total': 4, 'vacant': 2, 'occupied': 2, 'reserved': 0},
          },
        ],
        'GET /properties/p1/availability': {
          'property_id': 'p1',
          'rooms': 2,
          'beds': {'total': 4, 'vacant': 2, 'occupied': 2, 'reserved': 0},
          'buildings': [],
        },
      });
      final bloc = BuildingsBloc(services.properties, propertyId: 'p1');
      addTearDown(bloc.close);

      bloc.add(const BuildingsLoadRequested());
      final loaded =
          await bloc.stream.firstWhere((s) => s.status == BuildingsStatus.loaded);
      expect(loaded.buildings.single.name, 'Block A');
      expect(loaded.availability?.beds.total, 4);
    });
  });
}
