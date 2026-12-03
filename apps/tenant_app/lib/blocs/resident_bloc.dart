import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pgms_core/pgms_core.dart';

import '../services.dart';

/// Everything the resident app needs for its home screen, loaded in one pass.
class ResidentSnapshot {
  const ResidentSnapshot({
    this.tenancy,
    this.invoices = const [],
    this.tickets = const [],
    this.notices = const [],
    this.payments = const [],
    this.meals = const [],
  });

  final Tenancy? tenancy;
  final List<Invoice> invoices;
  final List<Ticket> tickets;
  final List<Notice> notices;
  final List<Payment> payments;
  final List<MealPlan> meals;

  List<Invoice> get payable => invoices.where((i) => i.isPayable).toList();

  double get outstanding =>
      payable.fold<double>(0, (sum, invoice) => sum + invoice.balance);

  Invoice? get nextDue {
    final open = payable.toList()..sort((a, b) => a.dueDate.compareTo(b.dueDate));
    return open.isEmpty ? null : open.first;
  }

  int get openTickets => tickets.where((t) => !t.isResolved).length;

  Notice? get latestNotice => notices.isEmpty ? null : notices.first;

  /// The soonest upcoming meal the resident has not answered yet, else the
  /// soonest upcoming meal.
  MealPlan? get nextMeal {
    if (meals.isEmpty) return null;
    final pending = meals.where((m) => m.myResponse == null && !m.rsvpClosed).toList();
    return pending.isNotEmpty ? pending.first : meals.first;
  }

  int get mealsNeedingRsvp =>
      meals.where((m) => m.myResponse == null && !m.rsvpClosed).length;
}

sealed class ResidentEvent extends Equatable {
  const ResidentEvent();

  @override
  List<Object?> get props => const [];
}

class ResidentLoadRequested extends ResidentEvent {
  const ResidentLoadRequested();
}

class ResidentRefreshRequested extends ResidentEvent {
  const ResidentRefreshRequested();
}

enum ResidentStatus { initial, loading, ready, error }

class ResidentState extends Equatable {
  const ResidentState({
    this.status = ResidentStatus.initial,
    this.snapshot,
    this.error,
  });

  final ResidentStatus status;
  final ResidentSnapshot? snapshot;
  final String? error;

  bool get isLoading => status == ResidentStatus.loading;

  @override
  List<Object?> get props => [status, snapshot, error];
}

class ResidentBloc extends Bloc<ResidentEvent, ResidentState> {
  ResidentBloc(this._services) : super(const ResidentState()) {
    on<ResidentLoadRequested>(_onLoad);
    on<ResidentRefreshRequested>(_onLoad);
  }

  final AppServices _services;

  Future<void> _onLoad(ResidentEvent event, Emitter<ResidentState> emit) async {
    emit(ResidentState(status: ResidentStatus.loading, snapshot: state.snapshot));
    try {
      final results = await Future.wait([
        _services.tenants.myTenancy(),
        _services.billing.myInvoices(),
        _services.operations.myTickets(),
        _services.operations.notices(),
        _services.billing.myPayments(),
        _services.meals.meals(),
      ]);
      emit(ResidentState(
        status: ResidentStatus.ready,
        snapshot: ResidentSnapshot(
          tenancy: results[0] as Tenancy?,
          invoices: results[1] as List<Invoice>,
          tickets: results[2] as List<Ticket>,
          notices: results[3] as List<Notice>,
          payments: results[4] as List<Payment>,
          meals: results[5] as List<MealPlan>,
        ),
      ));
    } on ApiException catch (error) {
      emit(ResidentState(status: ResidentStatus.error, error: error.message));
    }
  }
}
