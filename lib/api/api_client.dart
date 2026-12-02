import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../core/constants.dart';
import '../core/exceptions.dart';

class ApiClient {
  ApiClient._();
  static final ApiClient instance = ApiClient._();

  final _storage = const FlutterSecureStorage();

  Dio get _dio {
    final dio = Dio(BaseOptions(
      baseUrl: AppConstants.baseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
      headers: {'Accept': 'application/json'},
    ));

    dio.interceptors.add(InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await _storage.read(key: AppConstants.keyToken);
        if (token != null) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
      onError: (error, handler) {
        final path = error.requestOptions.path;
        final isAuthAttempt = path.contains('/login.php') ||
            path.contains('/register.php') ||
            path.contains('/verify_otp.php') ||
            path.contains('/resend_otp.php') ||
            path.contains('/forgot_password.php');

        // A 401 while signing in means "wrong email/password", not an
        // expired session — let the real server message through.
        if (error.response?.statusCode == 401 && !isAuthAttempt) {
          handler.reject(DioException(
            requestOptions: error.requestOptions,
            error: const UnauthorizedException(),
          ));
          return;
        }
        handler.next(error);
      },
    ));

    return dio;
  }

  Future<Response> get(String path,
      {Map<String, dynamic>? queryParameters}) async {
    try {
      return await _dio.get(path, queryParameters: queryParameters);
    } on DioException catch (e) {
      throw _handle(e);
    }
  }

  Future<Response> post(String path, {dynamic data}) async {
    try {
      return await _dio.post(path, data: data);
    } on DioException catch (e) {
      throw _handle(e);
    }
  }

  Future<Response> put(String path, {dynamic data}) async {
    try {
      return await _dio.put(path, data: data);
    } on DioException catch (e) {
      throw _handle(e);
    }
  }

  AppException _handle(DioException e) {
    if (e.error is AppException) return e.error as AppException;
    if (e.type == DioExceptionType.connectionError ||
        e.type == DioExceptionType.unknown) {
      return const NetworkException();
    }
    final data = e.response?.data;
    final msg = data is Map && data['message'] is String
        ? data['message'] as String
        : null;
    return AppException(msg ?? e.message ?? 'Something went wrong.');
  }
}
