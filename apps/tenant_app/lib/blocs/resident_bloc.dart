import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pgms_core/pgms_core.dart';

import '../services.dart';

/// Everything the resident app needs for its home, payments, requests, notices,
/// and meals screens, loaded in one pass.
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

class ResidentReset extends ResidentEvent {
  const ResidentReset();
}

class ResidentMealRsvpSubmitted extends ResidentEvent {
  const ResidentMealRsvpSubmitted({required this.mealId, required this.status});

  final String mealId;
  final String status;

  @override
  List<Object?> get props => [mealId, status];
}

class ResidentMealRsvpCleared extends ResidentEvent {
  const ResidentMealRsvpCleared(this.mealId);

  final String mealId;

  @override
  List<Object?> get props => [mealId];
}

class ResidentActionFeedbackCleared extends ResidentEvent {
  const ResidentActionFeedbackCleared();
}

enum ResidentStatus { initial, loading, ready, error }

class ResidentState extends Equatable {
  const ResidentState({
    this.status = ResidentStatus.initial,
    this.snapshot,
    this.error,
    this.busyMealId,
    this.feedback,
    this.feedbackIsError = false,
  });

  final ResidentStatus status;
  final ResidentSnapshot? snapshot;
  final String? error;
  final String? busyMealId;
  final String? feedback;
  final bool feedbackIsError;

  bool get isLoading => status == ResidentStatus.loading;

  @override
  List<Object?> get props => [
        status,
        snapshot,
        error,
        busyMealId,
        feedback,
        feedbackIsError,
      ];
}

class ResidentBloc extends Bloc<ResidentEvent, ResidentState> {
  ResidentBloc(this._services) : super(const ResidentState()) {
    on<ResidentLoadRequested>(_onLoad);
    on<ResidentRefreshRequested>(_onLoad);
    on<ResidentReset>(_onReset);
    on<ResidentMealRsvpSubmitted>(_onMealRsvpSubmitted);
    on<ResidentMealRsvpCleared>(_onMealRsvpCleared);
    on<ResidentActionFeedbackCleared>(_onFeedbackCleared);
  }

  final AppServices _services;

  Future<void> _onLoad(ResidentEvent event, Emitter<ResidentState> emit) async {
    emit(ResidentState(
      status: ResidentStatus.loading,
      snapshot: state.snapshot,
    ));
    try {
      final snapshot = await _fetchSnapshot();
      emit(ResidentState(status: ResidentStatus.ready, snapshot: snapshot));
    } on ApiException catch (error) {
      emit(ResidentState(status: ResidentStatus.error, error: error.message));
    }
  }

  Future<void> _onReset(ResidentReset event, Emitter<ResidentState> emit) async {
    emit(const ResidentState());
  }

  Future<void> _onMealRsvpSubmitted(
    ResidentMealRsvpSubmitted event,
    Emitter<ResidentState> emit,
  ) async {
    emit(ResidentState(
      status: state.status,
      snapshot: state.snapshot,
      busyMealId: event.mealId,
    ));
    try {
      await _services.meals.rsvp(event.mealId, status: event.status);
      final snapshot = await _fetchSnapshot();
      emit(ResidentState(
        status: ResidentStatus.ready,
        snapshot: snapshot,
        feedback: event.status == 'joining'
            ? 'See you at the table!'
            : 'Skipped this meal',
      ));
    } on ApiException catch (error) {
      emit(ResidentState(
        status: state.status,
        snapshot: state.snapshot,
        feedback: error.message,
        feedbackIsError: true,
      ));
    }
  }

  Future<void> _onMealRsvpCleared(
    ResidentMealRsvpCleared event,
    Emitter<ResidentState> emit,
  ) async {
    emit(ResidentState(
      status: state.status,
      snapshot: state.snapshot,
      busyMealId: event.mealId,
    ));
    try {
      await _services.meals.clearRsvp(event.mealId);
      final snapshot = await _fetchSnapshot();
      emit(ResidentState(
        status: ResidentStatus.ready,
        snapshot: snapshot,
      ));
    } on ApiException catch (error) {
      emit(ResidentState(
        status: state.status,
        snapshot: state.snapshot,
        feedback: error.message,
        feedbackIsError: true,
      ));
    }
  }

  Future<void> _onFeedbackCleared(
    ResidentActionFeedbackCleared event,
    Emitter<ResidentState> emit,
  ) async {
    emit(ResidentState(
      status: state.status,
      snapshot: state.snapshot,
      error: state.error,
      busyMealId: state.busyMealId,
    ));
  }

  Future<ResidentSnapshot> _fetchSnapshot() async {
    final results = await Future.wait([
      _services.tenants.myTenancy(),
      _services.billing.myInvoices(),
      _services.operations.myTickets(),
      _services.operations.notices(),
      _services.billing.myPayments(),
      _services.meals.meals(),
    ]);
    return ResidentSnapshot(
      tenancy: results[0] as Tenancy?,
      invoices: results[1] as List<Invoice>,
      tickets: results[2] as List<Ticket>,
      notices: results[3] as List<Notice>,
      payments: results[4] as List<Payment>,
      meals: results[5] as List<MealPlan>,
    );
  }
}
