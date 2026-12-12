import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pgms_core/pgms_core.dart';

sealed class DashboardEvent extends Equatable {
  const DashboardEvent();

  @override
  List<Object?> get props => const [];
}

class DashboardLoadRequested extends DashboardEvent {
  const DashboardLoadRequested({this.propertyId, this.refresh = false});

  final String? propertyId;
  final bool refresh;

  @override
  List<Object?> get props => [propertyId, refresh];
}

enum DashboardStatus { initial, loading, loaded, failure }

class DashboardState extends Equatable {
  const DashboardState({
    this.status = DashboardStatus.initial,
    this.data,
    this.propertyId,
    this.error,
    this.refreshing = false,
  });

  final DashboardStatus status;
  final Dashboard? data;
  final String? propertyId;
  final String? error;
  final bool refreshing;

  @override
  List<Object?> get props => [status, data, propertyId, error, refreshing];
}

/// Manages analytics KPIs, trends, and forecasts for the Dashboard screen.
class DashboardBloc extends Bloc<DashboardEvent, DashboardState> {
  DashboardBloc(this._repository) : super(const DashboardState()) {
    on<DashboardLoadRequested>(_onLoad);
  }

  final DashboardRepository _repository;

  Future<void> _onLoad(
    DashboardLoadRequested event,
    Emitter<DashboardState> emit,
  ) async {
    final keepData = event.refresh && state.data != null && state.propertyId == event.propertyId;
    emit(DashboardState(
      status: keepData ? DashboardStatus.loaded : DashboardStatus.loading,
      data: keepData ? state.data : null,
      propertyId: event.propertyId,
      refreshing: keepData,
    ));
    try {
      final result = await _repository.load(propertyId: event.propertyId);
      emit(DashboardState(
        status: DashboardStatus.loaded,
        data: result,
        propertyId: event.propertyId,
      ));
    } on ApiException catch (error) {
      emit(DashboardState(
        status: keepData ? DashboardStatus.loaded : DashboardStatus.failure,
        data: keepData ? state.data : null,
        propertyId: event.propertyId,
        error: error.message,
      ));
    }
  }
}
