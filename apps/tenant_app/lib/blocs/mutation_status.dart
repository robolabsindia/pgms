import 'package:flutter_bloc/flutter_bloc.dart';

/// Awaits the next emitted state matching [predicate] so `RefreshIndicator`
/// remains visible until the underlying BLoC finishes reloading.
Future<void> waitForState<S>(
  BlocBase<S> bloc,
  bool Function(S state) predicate,
) async {
  try {
    await bloc.stream.firstWhere(predicate).timeout(const Duration(seconds: 30));
  } catch (_) {
    // Ignore stream close or timeout so RefreshIndicator never hangs.
  }
}
