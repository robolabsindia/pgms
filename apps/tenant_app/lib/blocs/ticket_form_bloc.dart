import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:pgms_core/pgms_core.dart';

sealed class TicketFormEvent extends Equatable {
  const TicketFormEvent();

  @override
  List<Object?> get props => const [];
}

class TicketSubmitted extends TicketFormEvent {
  const TicketSubmitted({
    required this.propertyId,
    required this.title,
    required this.description,
    required this.category,
    required this.priority,
    this.photoPath,
  });

  final String propertyId;
  final String title;
  final String description;
  final String category;
  final String priority;
  final String? photoPath;

  @override
  List<Object?> get props =>
      [propertyId, title, description, category, priority, photoPath];
}

enum TicketFormStatus { idle, submitting, success, failure }

class TicketFormState extends Equatable {
  const TicketFormState({
    this.status = TicketFormStatus.idle,
    this.error,
    this.photoUploadFailed = false,
  });

  final TicketFormStatus status;
  final String? error;
  final bool photoUploadFailed;

  @override
  List<Object?> get props => [status, error, photoUploadFailed];
}

/// Handles creating a maintenance request and optionally attaching a photo.
class TicketFormBloc extends Bloc<TicketFormEvent, TicketFormState> {
  TicketFormBloc(this._operations) : super(const TicketFormState()) {
    on<TicketSubmitted>(_onSubmitted);
  }

  final OperationsRepository _operations;

  Future<void> _onSubmitted(
    TicketSubmitted event,
    Emitter<TicketFormState> emit,
  ) async {
    emit(const TicketFormState(status: TicketFormStatus.submitting));
    try {
      final ticket = await _operations.createTicket(
        propertyId: event.propertyId,
        title: event.title.trim(),
        description: event.description.trim(),
        category: event.category,
        priority: event.priority,
      );
      var photoFailed = false;
      if (event.photoPath != null && event.photoPath!.isNotEmpty) {
        try {
          await _operations.uploadPhoto(ticket.id, event.photoPath!);
        } catch (_) {
          // Covers both ApiException and local file-access failures so the
          // already-created ticket still returns success with a warning flag.
          photoFailed = true;
        }
      }
      emit(TicketFormState(
        status: TicketFormStatus.success,
        photoUploadFailed: photoFailed,
      ));
    } on ApiException catch (error) {
      emit(TicketFormState(
        status: TicketFormStatus.failure,
        error: error.message,
      ));
    }
  }
}
