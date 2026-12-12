import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pgms_core/pgms_core.dart';

sealed class MyVisitorsEvent extends Equatable {
  const MyVisitorsEvent();

  @override
  List<Object?> get props => const [];
}

class MyVisitorsLoadRequested extends MyVisitorsEvent {
  const MyVisitorsLoadRequested();
}

class MyVisitorsReset extends MyVisitorsEvent {
  const MyVisitorsReset();
}

enum MyVisitorsStatus { initial, loading, loaded, failure }

class MyVisitorsState extends Equatable {
  const MyVisitorsState({
    this.status = MyVisitorsStatus.initial,
    this.visitors = const [],
    this.error,
  });

  final MyVisitorsStatus status;
  final List<Visitor> visitors;
  final String? error;

  @override
  List<Object?> get props => [status, visitors, error];
}

/// Loads visitors registered against the signed-in resident's room.
class MyVisitorsBloc extends Bloc<MyVisitorsEvent, MyVisitorsState> {
  MyVisitorsBloc(this._visitors) : super(const MyVisitorsState()) {
    on<MyVisitorsLoadRequested>(_onLoad);
    on<MyVisitorsReset>(_onReset);
  }

  final VisitorRepository _visitors;

  Future<void> _onLoad(
    MyVisitorsLoadRequested event,
    Emitter<MyVisitorsState> emit,
  ) async {
    emit(MyVisitorsState(
      status: MyVisitorsStatus.loading,
      visitors: state.visitors,
    ));
    try {
      final rows = await _visitors.myVisitors();
      emit(MyVisitorsState(status: MyVisitorsStatus.loaded, visitors: rows));
    } on ApiException catch (error) {
      emit(MyVisitorsState(
        status: MyVisitorsStatus.failure,
        visitors: state.visitors,
        error: error.message,
      ));
    }
  }

  Future<void> _onReset(
    MyVisitorsReset event,
    Emitter<MyVisitorsState> emit,
  ) async {
    emit(const MyVisitorsState());
  }
}
