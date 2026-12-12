import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pgms_core/pgms_core.dart';

sealed class AccessEvent extends Equatable {
  const AccessEvent();

  @override
  List<Object?> get props => const [];
}

class AccessLoadRequested extends AccessEvent {
  const AccessLoadRequested();
}

class AccessReset extends AccessEvent {
  const AccessReset();
}

enum AccessStatus { initial, loading, loaded, failure }

class AccessState extends Equatable {
  const AccessState({
    this.status = AccessStatus.initial,
    this.access,
    this.error,
  });

  final AccessStatus status;
  final MyAccess? access;
  final String? error;

  /// Owners implicitly hold every permission. While `/permissions` is loading
  /// (or if it transiently fails), allow access so navigation never locks out
  /// prematurely; server-side RBAC remains authoritative.
  bool can(String permission) {
    final current = access;
    if (current == null) return true;
    return current.role == 'owner' || current.can(permission);
  }

  @override
  List<Object?> get props => [status, access, error];
}

/// Manages signed-in user role and capability tokens (`MyAccess`).
class AccessBloc extends Bloc<AccessEvent, AccessState> {
  AccessBloc(this._access) : super(const AccessState()) {
    on<AccessLoadRequested>(_onLoad);
    on<AccessReset>(_onReset);
  }

  final AccessRepository _access;

  Future<void> _onLoad(
    AccessLoadRequested event,
    Emitter<AccessState> emit,
  ) async {
    emit(AccessState(status: AccessStatus.loading, access: state.access));
    try {
      final result = await _access.myAccess();
      emit(AccessState(status: AccessStatus.loaded, access: result));
    } on ApiException catch (error) {
      emit(AccessState(
        status: AccessStatus.failure,
        access: state.access,
        error: error.message,
      ));
    }
  }

  Future<void> _onReset(AccessReset event, Emitter<AccessState> emit) async {
    emit(const AccessState());
  }
}
