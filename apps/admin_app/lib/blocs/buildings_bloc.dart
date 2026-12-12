import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pgms_core/pgms_core.dart';

import 'mutation_status.dart';

sealed class BuildingsEvent extends Equatable {
  const BuildingsEvent();

  @override
  List<Object?> get props => const [];
}

class BuildingsLoadRequested extends BuildingsEvent {
  const BuildingsLoadRequested({this.showInactive, this.refresh = false});

  final bool? showInactive;
  final bool refresh;

  @override
  List<Object?> get props => [showInactive, refresh];
}

class BuildingSaved extends BuildingsEvent {
  const BuildingSaved({
    this.existing,
    required this.name,
    required this.code,
    required this.floors,
    required this.notes,
  });

  final Building? existing;
  final String name;
  final String code;
  final int floors;
  final String notes;

  @override
  List<Object?> get props => [existing, name, code, floors, notes];
}

class BuildingStatusToggled extends BuildingsEvent {
  const BuildingStatusToggled(this.building);

  final Building building;

  @override
  List<Object?> get props => [building];
}

class BuildingDeleted extends BuildingsEvent {
  const BuildingDeleted(this.building);

  final Building building;

  @override
  List<Object?> get props => [building];
}

class BuildingsFeedbackCleared extends BuildingsEvent {
  const BuildingsFeedbackCleared();
}

enum BuildingsStatus { initial, loading, loaded, failure }

class BuildingsState extends Equatable {
  const BuildingsState({
    this.status = BuildingsStatus.initial,
    this.submitStatus = MutationStatus.idle,
    this.buildings = const [],
    this.availability,
    this.showInactive = false,
    this.error,
    this.feedback,
    this.feedbackIsError = false,
    this.refreshing = false,
  });

  final BuildingsStatus status;
  final MutationStatus submitStatus;
  final List<Building> buildings;
  final PropertyAvailability? availability;
  final bool showInactive;
  final String? error;
  final String? feedback;
  final bool feedbackIsError;
  final bool refreshing;

  BuildingsState copyWith({
    BuildingsStatus? status,
    MutationStatus? submitStatus,
    List<Building>? buildings,
    PropertyAvailability? availability,
    bool? showInactive,
    String? error,
    bool clearError = false,
    String? feedback,
    bool clearFeedback = false,
    bool? feedbackIsError,
    bool? refreshing,
  }) =>
      BuildingsState(
        status: status ?? this.status,
        submitStatus: submitStatus ?? this.submitStatus,
        buildings: buildings ?? this.buildings,
        availability: availability ?? this.availability,
        showInactive: showInactive ?? this.showInactive,
        error: clearError ? null : (error ?? this.error),
        feedback: clearFeedback ? null : (feedback ?? this.feedback),
        feedbackIsError: feedbackIsError ?? this.feedbackIsError,
        refreshing: refreshing ?? this.refreshing,
      );

  @override
  List<Object?> get props => [
        status,
        submitStatus,
        buildings,
        availability,
        showInactive,
        error,
        feedback,
        feedbackIsError,
        refreshing,
      ];
}

/// Manages building blocks and property-wide bed availability for one property.
class BuildingsBloc extends Bloc<BuildingsEvent, BuildingsState> {
  BuildingsBloc(this._properties, {required this.propertyId})
      : super(const BuildingsState()) {
    on<BuildingsLoadRequested>(_onLoad);
    on<BuildingSaved>(_onSaved);
    on<BuildingStatusToggled>(_onToggleStatus);
    on<BuildingDeleted>(_onDeleted);
    on<BuildingsFeedbackCleared>(_onFeedbackCleared);
  }

  final PropertyRepository _properties;
  final String propertyId;

  Future<void> _onLoad(
    BuildingsLoadRequested event,
    Emitter<BuildingsState> emit,
  ) async {
    final nextInactive = event.showInactive ?? state.showInactive;
    final keepData = event.refresh && state.status == BuildingsStatus.loaded;
    emit(state.copyWith(
      status: keepData ? BuildingsStatus.loaded : BuildingsStatus.loading,
      showInactive: nextInactive,
      clearError: true,
      clearFeedback: true,
      submitStatus: MutationStatus.idle,
      refreshing: keepData,
    ));
    await _reload(emit, keepOnError: keepData);
  }

  Future<void> _onSaved(
    BuildingSaved event,
    Emitter<BuildingsState> emit,
  ) async {
    emit(state.copyWith(submitStatus: MutationStatus.submitting, clearFeedback: true));
    try {
      if (event.existing == null) {
        await _properties.createBuilding(
          propertyId,
          name: event.name.trim(),
          code: event.code.trim().toUpperCase(),
          floors: event.floors.clamp(1, 100),
          notes: event.notes.trim(),
        );
      } else {
        await _properties.updateBuilding(event.existing!.id, {
          'name': event.name.trim(),
          'code': event.code.trim().toUpperCase(),
          'floors': event.floors.clamp(1, 100),
          'notes': event.notes.trim(),
        });
      }
      final data = await _fetch();
      emit(state.copyWith(
        status: BuildingsStatus.loaded,
        submitStatus: MutationStatus.success,
        buildings: data.$1,
        availability: data.$2,
      ));
    } on ApiException catch (error) {
      emit(state.copyWith(
        submitStatus: MutationStatus.failure,
        feedback: error.message,
        feedbackIsError: true,
      ));
    }
  }

  Future<void> _onToggleStatus(
    BuildingStatusToggled event,
    Emitter<BuildingsState> emit,
  ) async {
    final building = event.building;
    final deactivating = building.isActive;
    await _runMutation(
      emit,
      action: () => deactivating
          ? _properties.deactivateBuilding(building.id)
          : _properties.reactivateBuilding(building.id),
      successMessage:
          '${building.name} ${deactivating ? 'deactivated' : 'reactivated'}',
    );
  }

  Future<void> _onDeleted(
    BuildingDeleted event,
    Emitter<BuildingsState> emit,
  ) async {
    await _runMutation(
      emit,
      action: () => _properties.deleteBuilding(event.building.id),
      successMessage: '${event.building.name} deleted',
    );
  }

  Future<void> _onFeedbackCleared(
    BuildingsFeedbackCleared event,
    Emitter<BuildingsState> emit,
  ) async {
    emit(state.copyWith(
      clearFeedback: true,
      feedbackIsError: false,
      submitStatus: MutationStatus.idle,
    ));
  }

  Future<(List<Building>, PropertyAvailability)> _fetch() async {
    final buildings = await _properties.buildings(
      propertyId,
      includeInactive: state.showInactive,
    );
    final availability = await _properties.availability(propertyId);
    return (buildings, availability);
  }

  Future<void> _runMutation(
    Emitter<BuildingsState> emit, {
    required Future<void> Function() action,
    required String successMessage,
  }) async {
    emit(state.copyWith(clearFeedback: true));
    try {
      await action();
      final data = await _fetch();
      emit(state.copyWith(
        status: BuildingsStatus.loaded,
        buildings: data.$1,
        availability: data.$2,
        feedback: successMessage,
        feedbackIsError: false,
      ));
    } on ApiException catch (error) {
      emit(state.copyWith(
        feedback: error.message,
        feedbackIsError: true,
      ));
    }
  }

  Future<void> _reload(
    Emitter<BuildingsState> emit, {
    bool keepOnError = false,
  }) async {
    try {
      final data = await _fetch();
      emit(state.copyWith(
        status: BuildingsStatus.loaded,
        buildings: data.$1,
        availability: data.$2,
        clearError: true,
        refreshing: false,
      ));
    } on ApiException catch (error) {
      emit(state.copyWith(
        status: keepOnError ? BuildingsStatus.loaded : BuildingsStatus.failure,
        error: keepOnError ? null : error.message,
        feedback: keepOnError ? error.message : null,
        feedbackIsError: keepOnError,
        refreshing: false,
      ));
    }
  }
}
