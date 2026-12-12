import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pgms_core/pgms_core.dart';

sealed class PayRentEvent extends Equatable {
  const PayRentEvent();

  @override
  List<Object?> get props => const [];
}

class PayRentSubmitted extends PayRentEvent {
  const PayRentSubmitted({
    required this.invoiceId,
    required this.amount,
    required this.method,
  });

  final String invoiceId;
  final double amount;
  final String method;

  @override
  List<Object?> get props => [invoiceId, amount, method];
}

enum PayRentStatus { idle, submitting, success, failure }

class PayRentState extends Equatable {
  const PayRentState({
    this.status = PayRentStatus.idle,
    this.result,
    this.error,
  });

  final PayRentStatus status;
  final CheckoutResult? result;
  final String? error;

  @override
  List<Object?> get props => [status, result, error];
}

/// Executes simulated checkout for a single resident invoice.
class PayRentBloc extends Bloc<PayRentEvent, PayRentState> {
  PayRentBloc(this._billing) : super(const PayRentState()) {
    on<PayRentSubmitted>(_onSubmitted);
  }

  final BillingRepository _billing;

  Future<void> _onSubmitted(
    PayRentSubmitted event,
    Emitter<PayRentState> emit,
  ) async {
    emit(const PayRentState(status: PayRentStatus.submitting));
    try {
      final result = await _billing.checkout(
        invoiceId: event.invoiceId,
        amount: event.amount,
        method: event.method,
      );
      emit(PayRentState(status: PayRentStatus.success, result: result));
    } on ApiException catch (error) {
      emit(PayRentState(status: PayRentStatus.failure, error: error.message));
    }
  }
}
