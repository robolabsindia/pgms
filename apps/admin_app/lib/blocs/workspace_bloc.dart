import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pgms_core/pgms_core.dart';

import '../services.dart';

sealed class WorkspaceEvent extends Equatable {
  const WorkspaceEvent();

  @override
  List<Object?> get props => const [];
}

class WorkspaceLoadRequested extends WorkspaceEvent {
  const WorkspaceLoadRequested();
}

class WorkspaceSelected extends WorkspaceEvent {
  const WorkspaceSelected(this.propertyId);

  final String? propertyId;

  @override
  List<Object?> get props => [propertyId];
}

class WorkspaceReset extends WorkspaceEvent {
  const WorkspaceReset();
}

class WorkspaceState extends Equatable {
  const WorkspaceState({
    this.loading = true,
    this.properties = const [],
    this.selectedId,
    this.error,
  });

  final bool loading;
  final List<Property> properties;
  final String? selectedId;
  final String? error;

  Property? get selected {
    if (selectedId == null) return null;
    for (final property in properties) {
      if (property.id == selectedId) return property;
    }
    return properties.isEmpty ? null : properties.first;
  }

  /// `null` means "all properties" — used by dashboard and reports.
  String? get scopeId => selectedId;

  String get scopeLabel => selected?.name ?? 'All properties';

  @override
  List<Object?> get props => [loading, properties, selectedId, error];
}

class WorkspaceBloc extends Bloc<WorkspaceEvent, WorkspaceState> {
  WorkspaceBloc(this._services) : super(const WorkspaceState()) {
    on<WorkspaceLoadRequested>(_onLoad);
    on<WorkspaceSelected>(_onSelect);
    on<WorkspaceReset>(_onReset);
  }

  final AppServices _services;

  Future<void> _onLoad(WorkspaceLoadRequested event, Emitter<WorkspaceState> emit) async {
    emit(WorkspaceState(loading: true, properties: state.properties, selectedId: state.selectedId));
    try {
      final properties = await _services.properties.list();
      final selected = state.selectedId ??
          (properties.isEmpty ? null : properties.first.id);
      emit(WorkspaceState(
        loading: false,
        properties: properties,
        selectedId: selected,
      ));
    } on ApiException catch (error) {
      emit(WorkspaceState(
        loading: false,
        properties: state.properties,
        selectedId: state.selectedId,
        error: error.message,
      ));
    }
  }

  Future<void> _onSelect(WorkspaceSelected event, Emitter<WorkspaceState> emit) async {
    emit(WorkspaceState(
      loading: false,
      properties: state.properties,
      selectedId: event.propertyId,
      error: null,
    ));
  }

  Future<void> _onReset(WorkspaceReset event, Emitter<WorkspaceState> emit) async {
    emit(const WorkspaceState(loading: false));
  }
}
