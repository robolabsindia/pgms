import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pgms_core/pgms_core.dart';

import '../services.dart';

sealed class AuthEvent extends Equatable {
  const AuthEvent();

  @override
  List<Object?> get props => const [];
}

class AuthStarted extends AuthEvent {
  const AuthStarted();
}

class AuthLoginRequested extends AuthEvent {
  const AuthLoginRequested({required this.email, required this.password});

  final String email;
  final String password;

  @override
  List<Object?> get props => [email, password];
}

class AuthRegisterRequested extends AuthEvent {
  const AuthRegisterRequested({
    required this.orgName,
    required this.fullName,
    required this.email,
    required this.password,
  });

  final String orgName;
  final String fullName;
  final String email;
  final String password;

  @override
  List<Object?> get props => [orgName, fullName, email, password];
}

class AuthLogoutRequested extends AuthEvent {
  const AuthLogoutRequested();
}

enum AuthStatus { unknown, unauthenticated, authenticated }

class AuthState extends Equatable {
  const AuthState({
    this.status = AuthStatus.unknown,
    this.user,
    this.error,
    this.busy = false,
  });

  final AuthStatus status;
  final AppUser? user;
  final String? error;
  final bool busy;

  bool get isAuthenticated => status == AuthStatus.authenticated && user != null;

  AuthState copyWith({
    AuthStatus? status,
    AppUser? user,
    String? error,
    bool? busy,
    bool clearError = false,
    bool clearUser = false,
  }) =>
      AuthState(
        status: status ?? this.status,
        user: clearUser ? null : (user ?? this.user),
        error: clearError ? null : (error ?? this.error),
        busy: busy ?? this.busy,
      );

  @override
  List<Object?> get props => [status, user, error, busy];
}

class AuthBloc extends Bloc<AuthEvent, AuthState> {
  AuthBloc(this._services) : super(const AuthState()) {
    _services.client.onSessionExpired = () => add(const AuthLogoutRequested());

    on<AuthStarted>(_onStarted);
    on<AuthLoginRequested>(_onLogin);
    on<AuthRegisterRequested>(_onRegister);
    on<AuthLogoutRequested>(_onLogout);
  }

  final AppServices _services;

  Future<void> _onStarted(AuthStarted event, Emitter<AuthState> emit) async {
    final token = await _services.tokenStore.readAccessToken();
    if (token == null || token.isEmpty) {
      emit(const AuthState(status: AuthStatus.unauthenticated));
      return;
    }
    try {
      final user = await _services.auth.me();
      emit(AuthState(status: AuthStatus.authenticated, user: user));
    } on ApiException {
      await _services.tokenStore.clear();
      emit(const AuthState(status: AuthStatus.unauthenticated));
    }
  }

  Future<void> _onLogin(AuthLoginRequested event, Emitter<AuthState> emit) async {
    emit(state.copyWith(busy: true, clearError: true));
    try {
      final session = await _services.auth.login(
        email: event.email.trim(),
        password: event.password,
      );
      await _services.tokenStore.save(
        accessToken: session.tokens.accessToken,
        refreshToken: session.tokens.refreshToken,
      );
      emit(AuthState(status: AuthStatus.authenticated, user: session.user));
    } on ApiException catch (error) {
      emit(AuthState(
        status: AuthStatus.unauthenticated,
        busy: false,
        error: error.message,
      ));
    }
  }

  Future<void> _onRegister(AuthRegisterRequested event, Emitter<AuthState> emit) async {
    emit(state.copyWith(busy: true, clearError: true));
    try {
      final session = await _services.auth.register(
        orgName: event.orgName.trim(),
        fullName: event.fullName.trim(),
        email: event.email.trim(),
        password: event.password,
      );
      await _services.tokenStore.save(
        accessToken: session.tokens.accessToken,
        refreshToken: session.tokens.refreshToken,
      );
      emit(AuthState(status: AuthStatus.authenticated, user: session.user));
    } on ApiException catch (error) {
      emit(AuthState(
        status: AuthStatus.unauthenticated,
        busy: false,
        error: error.message,
      ));
    }
  }

  Future<void> _onLogout(AuthLogoutRequested event, Emitter<AuthState> emit) async {
    // Best effort: a failed revoke must never trap the user inside the app.
    final refreshToken = await _services.tokenStore.readRefreshToken();
    if (refreshToken != null && refreshToken.isNotEmpty) {
      try {
        await _services.access.logout(refreshToken);
      } on ApiException {
        // Offline or already revoked — the local clear below still signs out.
      }
    }
    await _services.tokenStore.clear();
    emit(const AuthState(status: AuthStatus.unauthenticated));
  }
}
