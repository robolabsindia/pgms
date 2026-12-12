import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pgms_core/pgms_core.dart';

sealed class InboxEvent extends Equatable {
  const InboxEvent();

  @override
  List<Object?> get props => const [];
}

class InboxLoadRequested extends InboxEvent {
  const InboxLoadRequested({this.onlyUnread, this.refresh = false});

  final bool? onlyUnread;
  final bool refresh;

  @override
  List<Object?> get props => [onlyUnread, refresh];
}

class InboxNotificationRead extends InboxEvent {
  const InboxNotificationRead(this.notification);

  final AppNotification notification;

  @override
  List<Object?> get props => [notification];
}

class InboxAllReadRequested extends InboxEvent {
  const InboxAllReadRequested();
}

class InboxNotificationDeleted extends InboxEvent {
  const InboxNotificationDeleted(this.notificationId);

  final String notificationId;

  @override
  List<Object?> get props => [notificationId];
}

class InboxReset extends InboxEvent {
  const InboxReset();
}

class InboxFeedbackCleared extends InboxEvent {
  const InboxFeedbackCleared();
}

enum InboxStatus { initial, loading, loaded, failure }

class InboxState extends Equatable {
  const InboxState({
    this.status = InboxStatus.initial,
    this.items = const [],
    this.unreadCount = 0,
    this.onlyUnread = false,
    this.error,
    this.feedback,
    this.feedbackIsError = false,
    this.refreshing = false,
  });

  final InboxStatus status;
  final List<AppNotification> items;
  final int unreadCount;
  final bool onlyUnread;
  final String? error;
  final String? feedback;
  final bool feedbackIsError;
  final bool refreshing;

  InboxState copyWith({
    InboxStatus? status,
    List<AppNotification>? items,
    int? unreadCount,
    bool? onlyUnread,
    String? error,
    bool clearError = false,
    String? feedback,
    bool clearFeedback = false,
    bool? feedbackIsError,
    bool? refreshing,
  }) =>
      InboxState(
        status: status ?? this.status,
        items: items ?? this.items,
        unreadCount: unreadCount ?? this.unreadCount,
        onlyUnread: onlyUnread ?? this.onlyUnread,
        error: clearError ? null : (error ?? this.error),
        feedback: clearFeedback ? null : (feedback ?? this.feedback),
        feedbackIsError: feedbackIsError ?? this.feedbackIsError,
        refreshing: refreshing ?? this.refreshing,
      );

  @override
  List<Object?> get props => [
        status,
        items,
        unreadCount,
        onlyUnread,
        error,
        feedback,
        feedbackIsError,
        refreshing,
      ];
}

/// Manages the resident's personal notification inbox and unread badge count.
class InboxBloc extends Bloc<InboxEvent, InboxState> {
  InboxBloc(this._notifications) : super(const InboxState()) {
    on<InboxLoadRequested>(_onLoad);
    on<InboxNotificationRead>(_onRead);
    on<InboxAllReadRequested>(_onMarkAll);
    on<InboxNotificationDeleted>(_onDelete);
    on<InboxReset>(_onReset);
    on<InboxFeedbackCleared>(_onFeedbackCleared);
  }

  final NotificationRepository _notifications;

  Future<void> _onLoad(
    InboxLoadRequested event,
    Emitter<InboxState> emit,
  ) async {
    final nextOnlyUnread = event.onlyUnread ?? state.onlyUnread;
    final keepData = event.refresh && state.status == InboxStatus.loaded;
    emit(state.copyWith(
      status: keepData ? InboxStatus.loaded : InboxStatus.loading,
      onlyUnread: nextOnlyUnread,
      clearError: true,
      clearFeedback: true,
      refreshing: keepData,
    ));
    await _reload(emit, onlyUnread: nextOnlyUnread, keepOnError: keepData);
  }

  Future<void> _onRead(
    InboxNotificationRead event,
    Emitter<InboxState> emit,
  ) async {
    if (event.notification.isRead) return;
    emit(state.copyWith(clearFeedback: true));
    try {
      await _notifications.markRead(event.notification.id);
      await _reload(emit, onlyUnread: state.onlyUnread, keepOnError: true);
    } on ApiException catch (error) {
      emit(state.copyWith(feedback: error.message, feedbackIsError: true));
    }
  }

  Future<void> _onMarkAll(
    InboxAllReadRequested event,
    Emitter<InboxState> emit,
  ) async {
    emit(state.copyWith(clearFeedback: true));
    try {
      final marked = await _notifications.markAllRead();
      await _reload(
        emit,
        onlyUnread: state.onlyUnread,
        keepOnError: true,
        feedback: marked == 0 ? 'Nothing to clear' : 'Cleared $marked',
      );
    } on ApiException catch (error) {
      emit(state.copyWith(feedback: error.message, feedbackIsError: true));
    }
  }

  Future<void> _onDelete(
    InboxNotificationDeleted event,
    Emitter<InboxState> emit,
  ) async {
    emit(state.copyWith(clearFeedback: true));
    try {
      await _notifications.deleteMine(event.notificationId);
      await _reload(emit, onlyUnread: state.onlyUnread, keepOnError: true);
    } on ApiException catch (error) {
      emit(state.copyWith(feedback: error.message, feedbackIsError: true));
    }
  }

  Future<void> _onReset(InboxReset event, Emitter<InboxState> emit) async {
    emit(const InboxState());
  }

  Future<void> _onFeedbackCleared(
    InboxFeedbackCleared event,
    Emitter<InboxState> emit,
  ) async {
    emit(state.copyWith(clearFeedback: true, feedbackIsError: false));
  }

  Future<void> _reload(
    Emitter<InboxState> emit, {
    required bool onlyUnread,
    bool keepOnError = false,
    String? feedback,
  }) async {
    try {
      final rows = await _notifications.inbox(unread: onlyUnread ? true : null);
      final count = await _notifications.unreadCount();
      emit(state.copyWith(
        status: InboxStatus.loaded,
        items: rows,
        unreadCount: count,
        onlyUnread: onlyUnread,
        clearError: true,
        feedback: feedback,
        feedbackIsError: false,
        refreshing: false,
      ));
    } on ApiException catch (error) {
      emit(state.copyWith(
        status: keepOnError ? InboxStatus.loaded : InboxStatus.failure,
        error: keepOnError ? null : error.message,
        feedback: keepOnError ? error.message : null,
        feedbackIsError: keepOnError,
        refreshing: false,
      ));
    }
  }
}
