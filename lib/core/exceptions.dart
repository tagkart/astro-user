class AppException implements Exception {
  final String message;
  const AppException(this.message);

  @override
  String toString() => message;
}

class UnauthorizedException extends AppException {
  const UnauthorizedException([String msg = 'Session expired. Please login again.'])
      : super(msg);
}

class NetworkException extends AppException {
  const NetworkException([String msg = 'No internet connection.']) : super(msg);
}
