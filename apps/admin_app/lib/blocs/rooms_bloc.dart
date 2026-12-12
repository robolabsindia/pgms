import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pgms_core/pgms_core.dart';

import 'mutation_status.dart';

sealed class RoomsEvent extends Equatable {
  const RoomsEvent();

  @override
  List<Object?> get props => const [];
}

class RoomsScopeChanged extends RoomsEvent {
  const RoomsScopeChanged(this.propertyId, {this.refresh = false});

  final String? propertyId;
  final bool refresh;

  @override
  List<Object?> get props => [propertyId, refresh];
}

class RoomSaved extends RoomsEvent {
  const RoomSaved({
    required this.propertyId,
    this.existing,
    required this.number,
    required this.floor,
    required this.roomType,
    required this.isAc,
    required this.baseRent,
    this.bedCount = 0,
  });

  final String propertyId;
  final Room? existing;
  final String number;
  final int floor;
  final String roomType;
  final bool isAc;
  final double baseRent;
  final int bedCount;

  @override
  List<Object?> get props =>
      [propertyId, existing, number, floor, roomType, isAc, baseRent, bedCount];
}

class RoomDeleted extends RoomsEvent {
  const RoomDeleted(this.room);

  final Room room;

  @override
  List<Object?> get props => [room];
}

class BedAdded extends RoomsEvent {
  const BedAdded({required this.roomId, required this.label});

  final String roomId;
  final String label;

  @override
  List<Object?> get props => [roomId, label];
}

class BedStatusUpdated extends RoomsEvent {
  const BedStatusUpdated({required this.bedId, required this.status});

  final String bedId;
  final String status;

  @override
  List<Object?> get props => [bedId, status];
}

class BedDeleted extends RoomsEvent {
  const BedDeleted(this.bedId);

  final String bedId;

  @override
  List<Object?> get props => [bedId];
}

class RoomsFeedbackCleared extends RoomsEvent {
  const RoomsFeedbackCleared();
}

enum RoomsStatus { initial, loading, loaded, failure }

class RoomsState extends Equatable {
  const RoomsState({
    this.status = RoomsStatus.initial,
    this.submitStatus = MutationStatus.idle,
    this.propertyId,
    this.rooms = const [],
    this.error,
    this.feedback,
    this.feedbackIsError = false,
    this.refreshing = false,
  });

  final RoomsStatus status;
  final MutationStatus submitStatus;
  final String? propertyId;
  final List<Room> rooms;
  final String? error;
  final String? feedback;
  final bool feedbackIsError;
  final bool refreshing;

  RoomsState copyWith({
    RoomsStatus? status,
    MutationStatus? submitStatus,
    String? propertyId,
    bool clearPropertyId = false,
    List<Room>? rooms,
    String? error,
    bool clearError = false,
    String? feedback,
    bool clearFeedback = false,
    bool? feedbackIsError,
    bool? refreshing,
  }) =>
      RoomsState(
        status: status ?? this.status,
        submitStatus: submitStatus ?? this.submitStatus,
        propertyId: clearPropertyId ? null : (propertyId ?? this.propertyId),
        rooms: rooms ?? this.rooms,
        error: clearError ? null : (error ?? this.error),
        feedback: clearFeedback ? null : (feedback ?? this.feedback),
        feedbackIsError: feedbackIsError ?? this.feedbackIsError,
        refreshing: refreshing ?? this.refreshing,
      );

  @override
  List<Object?> get props => [
        status,
        submitStatus,
        propertyId,
        rooms,
        error,
        feedback,
        feedbackIsError,
        refreshing,
      ];
}

/// Manages room & bed inventory for the currently selected property.
class RoomsBloc extends Bloc<RoomsEvent, RoomsState> {
  RoomsBloc(this._properties) : super(const RoomsState()) {
    on<RoomsScopeChanged>(_onScopeChanged);
    on<RoomSaved>(_onRoomSaved);
    on<RoomDeleted>(_onRoomDeleted);
    on<BedAdded>(_onBedAdded);
    on<BedStatusUpdated>(_onBedStatusUpdated);
    on<BedDeleted>(_onBedDeleted);
    on<RoomsFeedbackCleared>(_onFeedbackCleared);
  }

  final PropertyRepository _properties;

  Future<void> _onScopeChanged(
    RoomsScopeChanged event,
    Emitter<RoomsState> emit,
  ) async {
    final propertyId = event.propertyId;
    if (propertyId == null) {
      emit(const RoomsState(status: RoomsStatus.loaded));
      return;
    }
    final keepData =
        event.refresh && state.propertyId == propertyId && state.status == RoomsStatus.loaded;
    emit(state.copyWith(
      status: keepData ? RoomsStatus.loaded : RoomsStatus.loading,
      propertyId: propertyId,
      rooms: keepData ? state.rooms : const [],
      clearError: true,
      clearFeedback: true,
      submitStatus: MutationStatus.idle,
      refreshing: keepData,
    ));
    await _reloadRooms(propertyId, emit, keepOnError: keepData);
  }

  Future<void> _onRoomSaved(
    RoomSaved event,
    Emitter<RoomsState> emit,
  ) async {
    emit(state.copyWith(submitStatus: MutationStatus.submitting, clearFeedback: true));
    try {
      if (event.existing != null) {
        await _properties.updateRoom(event.existing!.id, {
          'number': event.number.trim(),
          'floor': event.floor,
          'room_type': event.roomType,
          'is_ac': event.isAc,
          'base_rent': event.baseRent,
        });
      } else {
        final number = event.number.trim();
        await _properties.createRoom(
          event.propertyId,
          number: number,
          floor: event.floor,
          roomType: event.roomType,
          isAc: event.isAc,
          baseRent: event.baseRent,
          bedLabels: [
            for (var i = 0; i < event.bedCount; i++)
              '$number-${String.fromCharCode(65 + i)}',
          ],
        );
      }
      final rooms = await _properties.rooms(event.propertyId);
      emit(state.copyWith(
        status: RoomsStatus.loaded,
        submitStatus: MutationStatus.success,
        propertyId: event.propertyId,
        rooms: rooms,
      ));
    } on ApiException catch (error) {
      emit(state.copyWith(
        submitStatus: MutationStatus.failure,
        feedback: error.message,
        feedbackIsError: true,
      ));
    }
  }

  Future<void> _onRoomDeleted(
    RoomDeleted event,
    Emitter<RoomsState> emit,
  ) async {
    final propertyId = state.propertyId;
    if (propertyId == null) return;
    await _runMutation(
      emit,
      action: () => _properties.deleteRoom(event.room.id),
      propertyId: propertyId,
      successMessage: 'Room ${event.room.number} deleted',
    );
  }

  Future<void> _onBedAdded(
    BedAdded event,
    Emitter<RoomsState> emit,
  ) async {
    final propertyId = state.propertyId;
    if (propertyId == null) return;
    await _runMutation(
      emit,
      action: () => _properties.addBed(event.roomId, label: event.label),
      propertyId: propertyId,
    );
  }

  Future<void> _onBedStatusUpdated(
    BedStatusUpdated event,
    Emitter<RoomsState> emit,
  ) async {
    final propertyId = state.propertyId;
    if (propertyId == null) return;
    await _runMutation(
      emit,
      action: () => _properties.updateBed(event.bedId, {'status': event.status}),
      propertyId: propertyId,
    );
  }

  Future<void> _onBedDeleted(
    BedDeleted event,
    Emitter<RoomsState> emit,
  ) async {
    final propertyId = state.propertyId;
    if (propertyId == null) return;
    await _runMutation(
      emit,
      action: () => _properties.deleteBed(event.bedId),
      propertyId: propertyId,
    );
  }

  Future<void> _onFeedbackCleared(
    RoomsFeedbackCleared event,
    Emitter<RoomsState> emit,
  ) async {
    emit(state.copyWith(
      clearFeedback: true,
      feedbackIsError: false,
      submitStatus: MutationStatus.idle,
    ));
  }

  Future<void> _runMutation(
    Emitter<RoomsState> emit, {
    required Future<void> Function() action,
    required String propertyId,
    String? successMessage,
  }) async {
    emit(state.copyWith(clearFeedback: true));
    try {
      await action();
      final rooms = await _properties.rooms(propertyId);
      emit(state.copyWith(
        status: RoomsStatus.loaded,
        rooms: rooms,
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

  Future<void> _reloadRooms(
    String propertyId,
    Emitter<RoomsState> emit, {
    bool keepOnError = false,
  }) async {
    try {
      final rooms = await _properties.rooms(propertyId);
      emit(state.copyWith(
        status: RoomsStatus.loaded,
        propertyId: propertyId,
        rooms: rooms,
        clearError: true,
        refreshing: false,
      ));
    } on ApiException catch (error) {
      emit(state.copyWith(
        status: keepOnError ? RoomsStatus.loaded : RoomsStatus.failure,
        error: keepOnError ? null : error.message,
        feedback: keepOnError ? error.message : null,
        feedbackIsError: keepOnError,
        refreshing: false,
      ));
    }
  }
}
