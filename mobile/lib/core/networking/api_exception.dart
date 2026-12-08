/// A failure the UI can explain. Every network or server error is mapped to one of these, so
/// screens never see raw Dio errors, stack traces or server internals.
class ApiException implements Exception {
  const ApiException({
    required this.code,
    required this.message,
    this.status,
    this.fieldErrors = const {},
    this.details,
  });

  /// Server error code (e.g. `PRICE_CHANGED`) or a client-side one: `NETWORK_ERROR`, `TIMEOUT`.
  final String code;
  final String message;
  final int? status;
  final Map<String, List<String>> fieldErrors;
  final Map<String, dynamic>? details;

  bool get isNetwork => code == 'NETWORK_ERROR' || code == 'TIMEOUT';
  bool get isUnauthenticated => status == 401;

  String? fieldError(String field) => fieldErrors[field]?.first;

  static const network = ApiException(
    code: 'NETWORK_ERROR',
    message: "You're offline or the server can't be reached. Check your connection and try again.",
  );
  static const timeout = ApiException(
    code: 'TIMEOUT',
    message: 'This is taking too long. Please try again.',
  );
  static const unknown = ApiException(
    code: 'INTERNAL_ERROR',
    message: 'Something went wrong. Please try again.',
  );

  @override
  String toString() => 'ApiException($code, $status): $message';
}

/// Turns any thrown error into a human-readable message for error states.
String describeError(Object error) => error is ApiException ? error.message : ApiException.unknown.message;
