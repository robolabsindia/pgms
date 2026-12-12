import 'package:flutter_bloc/flutter_bloc.dart';

/// Lifecycle for form submissions and imperative actions inside feature BLoCs.
enum MutationStatus { idle, submitting, success, failure }

/// Awaits the next emitted state matching [predicate], for `RefreshIndicator`.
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
