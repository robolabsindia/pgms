import 'package:flutter/widgets.dart';
import 'package:pgms_core/pgms_core.dart';

import 'config.dart';

/// Holds the single [ApiClient] plus every repository, and exposes them to the
/// widget tree through [ServicesScope].
class AppServices {
  AppServices({ApiClient? client, TokenStore? tokenStore})
      : tokenStore = tokenStore ?? SecureTokenStore(),
        client = client ??
            ApiClient(
              baseUrl: AppConfig.apiBaseUrl,
              tokenStore: tokenStore ?? SecureTokenStore(),
            ) {
    auth = AuthRepository(this.client);
    properties = PropertyRepository(this.client);
    tenants = TenantRepository(this.client);
    billing = BillingRepository(this.client);
    finance = FinanceRepository(this.client);
    operations = OperationsRepository(this.client);
    meals = MealsRepository(this.client);
    dashboard = DashboardRepository(this.client);
    visitors = VisitorRepository(this.client);
    notifications = NotificationRepository(this.client);
    staff = StaffRepository(this.client);
    access = AccessRepository(this.client);
  }

  final ApiClient client;
  final TokenStore tokenStore;
  late final AuthRepository auth;
  late final PropertyRepository properties;
  late final TenantRepository tenants;
  late final BillingRepository billing;
  late final FinanceRepository finance;
  late final OperationsRepository operations;
  late final MealsRepository meals;
  late final VisitorRepository visitors;
  late final NotificationRepository notifications;
  late final StaffRepository staff;
  late final AccessRepository access;
  late final DashboardRepository dashboard;
}

class ServicesScope extends InheritedWidget {
  const ServicesScope({super.key, required this.services, required super.child});

  final AppServices services;

  static AppServices of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ServicesScope>();
    assert(scope != null, 'ServicesScope is missing above this widget');
    return scope!.services;
  }

  @override
  bool updateShouldNotify(ServicesScope oldWidget) => services != oldWidget.services;
}
