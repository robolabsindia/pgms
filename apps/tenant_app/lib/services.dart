import 'package:flutter/widgets.dart';
import 'package:pgms_core/pgms_core.dart';

import 'config.dart';

/// Holds the single [ApiClient] plus every repository, and exposes them to the
/// widget tree through [ServicesScope].
class AppServices {
  AppServices._(this.client, this.tokenStore) {
    auth = AuthRepository(client);
    properties = PropertyRepository(client);
    tenants = TenantRepository(client);
    billing = BillingRepository(client);
    operations = OperationsRepository(client);
    meals = MealsRepository(client);
    visitors = VisitorRepository(client);
    notifications = NotificationRepository(client);
  }

  factory AppServices({ApiClient? client, TokenStore? tokenStore}) {
    final store = tokenStore ?? SecureTokenStore();
    return AppServices._(
      client ?? ApiClient(baseUrl: AppConfig.apiBaseUrl, tokenStore: store),
      store,
    );
  }

  final ApiClient client;
  final TokenStore tokenStore;
  late final AuthRepository auth;
  late final PropertyRepository properties;
  late final TenantRepository tenants;
  late final BillingRepository billing;
  late final OperationsRepository operations;
  late final MealsRepository meals;
  late final VisitorRepository visitors;
  late final NotificationRepository notifications;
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
