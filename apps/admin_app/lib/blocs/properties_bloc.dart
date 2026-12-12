import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pgms_core/pgms_core.dart';

import 'mutation_status.dart';

sealed class PropertiesEvent extends Equatable {
  const PropertiesEvent();

  @override
  List<Object?> get props => const [];
}

class PropertiesLoadRequested extends PropertiesEvent {
  const PropertiesLoadRequested({this.refresh = false});

  final bool refresh;

  @override
  List<Object?> get props => [refresh];
}

class PropertiesFilterChanged extends PropertiesEvent {
  const PropertiesFilterChanged({
    this.propertyType,
    this.clearPropertyType = false,
    this.showInactive,
    this.search,
  });

  final String? propertyType;
  final bool clearPropertyType;
  final bool? showInactive;
  final String? search;

  @override
  List<Object?> get props =>
      [propertyType, clearPropertyType, showInactive, search];
}

class PropertySaved extends PropertiesEvent {
  const PropertySaved({
    this.existing,
    required this.name,
    required this.propertyType,
    required this.address,
    required this.city,
    required this.state,
    required this.pincode,
    required this.contactName,
    required this.contactPhone,
    required this.contactEmail,
    required this.description,
    required this.amenities,
    required this.fineGraceDays,
    required this.lateFeeFlat,
    required this.lateFeePercent,
    required this.rentDueDay,
    required this.noticePeriodDays,
    required this.defaultOccupancyType,
    required this.defaultMaxOccupants,
  });

  final Property? existing;
  final String name;
  final String propertyType;
  final String address;
  final String city;
  final String state;
  final String pincode;
  final String contactName;
  final String contactPhone;
  final String contactEmail;
  final String description;
  final List<String> amenities;
  final int fineGraceDays;
  final double lateFeeFlat;
  final double lateFeePercent;
  final int rentDueDay;
  final int noticePeriodDays;
  final String defaultOccupancyType;
  final int defaultMaxOccupants;

  @override
  List<Object?> get props => [
        existing,
        name,
        propertyType,
        address,
        city,
        state,
        pincode,
        contactName,
        contactPhone,
        contactEmail,
        description,
        amenities,
        fineGraceDays,
        lateFeeFlat,
        lateFeePercent,
        rentDueDay,
        noticePeriodDays,
        defaultOccupancyType,
        defaultMaxOccupants,
      ];
}

class PropertyStatusToggled extends PropertiesEvent {
  const PropertyStatusToggled(this.property);

  final Property property;

  @override
  List<Object?> get props => [property];
}

class PropertiesFeedbackCleared extends PropertiesEvent {
  const PropertiesFeedbackCleared();
}

enum PropertiesStatus { initial, loading, loaded, failure }

class PropertiesState extends Equatable {
  const PropertiesState({
    this.status = PropertiesStatus.initial,
    this.submitStatus = MutationStatus.idle,
    this.properties = const [],
    this.propertyType,
    this.showInactive = false,
    this.search = '',
    this.error,
    this.feedback,
    this.feedbackIsError = false,
    this.refreshing = false,
    this.workspaceSyncToken = 0,
  });

  final PropertiesStatus status;
  final MutationStatus submitStatus;
  final List<Property> properties;
  final String? propertyType;
  final bool showInactive;
  final String search;
  final String? error;
  final String? feedback;
  final bool feedbackIsError;
  final bool refreshing;
  final int workspaceSyncToken;

  PropertiesState copyWith({
    PropertiesStatus? status,
    MutationStatus? submitStatus,
    List<Property>? properties,
    String? propertyType,
    bool clearPropertyType = false,
    bool? showInactive,
    String? search,
    String? error,
    bool clearError = false,
    String? feedback,
    bool clearFeedback = false,
    bool? feedbackIsError,
    bool? refreshing,
    int? workspaceSyncToken,
  }) =>
      PropertiesState(
        status: status ?? this.status,
        submitStatus: submitStatus ?? this.submitStatus,
        properties: properties ?? this.properties,
        propertyType:
            clearPropertyType ? null : (propertyType ?? this.propertyType),
        showInactive: showInactive ?? this.showInactive,
        search: search ?? this.search,
        error: clearError ? null : (error ?? this.error),
        feedback: clearFeedback ? null : (feedback ?? this.feedback),
        feedbackIsError: feedbackIsError ?? this.feedbackIsError,
        refreshing: refreshing ?? this.refreshing,
        workspaceSyncToken: workspaceSyncToken ?? this.workspaceSyncToken,
      );

  @override
  List<Object?> get props => [
        status,
        submitStatus,
        properties,
        propertyType,
        showInactive,
        search,
        error,
        feedback,
        feedbackIsError,
        refreshing,
        workspaceSyncToken,
      ];
}

/// Manages properties catalogue, filters, and property CRUD / status changes.
class PropertiesBloc extends Bloc<PropertiesEvent, PropertiesState> {
  PropertiesBloc(this._properties) : super(const PropertiesState()) {
    on<PropertiesLoadRequested>(_onLoad);
    on<PropertiesFilterChanged>(_onFilterChanged);
    on<PropertySaved>(_onSaved);
    on<PropertyStatusToggled>(_onToggleStatus);
    on<PropertiesFeedbackCleared>(_onFeedbackCleared);
  }

  final PropertyRepository _properties;

  Future<void> _onLoad(
    PropertiesLoadRequested event,
    Emitter<PropertiesState> emit,
  ) async {
    final keepData = event.refresh && state.status == PropertiesStatus.loaded;
    emit(state.copyWith(
      status: keepData ? PropertiesStatus.loaded : PropertiesStatus.loading,
      clearError: true,
      clearFeedback: true,
      submitStatus: MutationStatus.idle,
      refreshing: keepData,
    ));
    await _fetchList(emit, keepOnError: keepData);
  }

  Future<void> _onFilterChanged(
    PropertiesFilterChanged event,
    Emitter<PropertiesState> emit,
  ) async {
    emit(state.copyWith(
      status: PropertiesStatus.loading,
      propertyType: event.propertyType,
      clearPropertyType: event.clearPropertyType,
      showInactive: event.showInactive,
      search: event.search,
      clearError: true,
    ));
    await _fetchList(emit);
  }

  Future<void> _onSaved(
    PropertySaved event,
    Emitter<PropertiesState> emit,
  ) async {
    emit(state.copyWith(submitStatus: MutationStatus.submitting, clearFeedback: true));
    try {
      if (event.existing == null) {
        await _properties.create(
          name: event.name,
          propertyType: event.propertyType,
          address: event.address,
          city: event.city,
          state: event.state,
          pincode: event.pincode,
          contactName: event.contactName,
          contactPhone: event.contactPhone,
          contactEmail: event.contactEmail,
          description: event.description,
          amenities: event.amenities,
          fineGraceDays: event.fineGraceDays,
          lateFeeFlat: event.lateFeeFlat,
          lateFeePercent: event.lateFeePercent,
          rentDueDay: event.rentDueDay,
          noticePeriodDays: event.noticePeriodDays,
          defaultOccupancyType: event.defaultOccupancyType,
          defaultMaxOccupants: event.defaultMaxOccupants,
        );
      } else {
        await _properties.update(event.existing!.id, {
          'name': event.name,
          'property_type': event.propertyType,
          'address': event.address,
          'city': event.city,
          'state': event.state,
          'pincode': event.pincode,
          'contact_name': event.contactName,
          'contact_phone': event.contactPhone,
          'contact_email': event.contactEmail,
          'description': event.description,
          'amenities': event.amenities,
          'fine_grace_days': event.fineGraceDays,
          'late_fee_flat': event.lateFeeFlat,
          'late_fee_percent': event.lateFeePercent,
          'rent_due_day': event.rentDueDay,
          'notice_period_days': event.noticePeriodDays,
          'default_occupancy_type': event.defaultOccupancyType,
          'default_max_occupants': event.defaultMaxOccupants,
        });
      }
      final items = await _query();
      emit(state.copyWith(
        status: PropertiesStatus.loaded,
        submitStatus: MutationStatus.success,
        properties: items,
        workspaceSyncToken: state.workspaceSyncToken + 1,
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
    PropertyStatusToggled event,
    Emitter<PropertiesState> emit,
  ) async {
    final property = event.property;
    final deactivating = property.isActive;
    emit(state.copyWith(clearFeedback: true));
    try {
      if (deactivating) {
        await _properties.deactivate(property.id);
      } else {
        await _properties.activate(property.id);
      }
      final items = await _query();
      emit(state.copyWith(
        status: PropertiesStatus.loaded,
        properties: items,
        feedback: '${property.name} ${deactivating ? 'deactivated' : 'reactivated'}',
        feedbackIsError: false,
        workspaceSyncToken: state.workspaceSyncToken + 1,
      ));
    } on ApiException catch (error) {
      emit(state.copyWith(
        feedback: error.message,
        feedbackIsError: true,
      ));
    }
  }

  Future<void> _onFeedbackCleared(
    PropertiesFeedbackCleared event,
    Emitter<PropertiesState> emit,
  ) async {
    emit(state.copyWith(
      clearFeedback: true,
      feedbackIsError: false,
      submitStatus: MutationStatus.idle,
    ));
  }

  Future<List<Property>> _query() => _properties.list(
        propertyType: state.propertyType,
        status: state.showInactive ? null : 'active',
        search: state.search.trim(),
      );

  Future<void> _fetchList(
    Emitter<PropertiesState> emit, {
    bool keepOnError = false,
  }) async {
    try {
      final items = await _query();
      emit(state.copyWith(
        status: PropertiesStatus.loaded,
        properties: items,
        clearError: true,
        refreshing: false,
      ));
    } on ApiException catch (error) {
      emit(state.copyWith(
        status: keepOnError ? PropertiesStatus.loaded : PropertiesStatus.failure,
        error: keepOnError ? null : error.message,
        feedback: keepOnError ? error.message : null,
        feedbackIsError: keepOnError,
        refreshing: false,
      ));
    }
  }
}
