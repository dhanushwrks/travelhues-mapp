import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'env.dart';
import 'session_controller.dart';

final dioProvider = Provider<Dio>((ref) {
  final dio = Dio(
    BaseOptions(
      baseUrl: AppEnv.apiBaseUrl,
      connectTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 30),
      headers: const {'Accept': 'application/json'},
    ),
  );

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        final session = ref.read(sessionProvider).value;
        final token = session?.token;
        if (token != null && token.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
      onError: (error, handler) async {
        final status = error.response?.statusCode;
        final options = error.requestOptions;
        final session = ref.read(sessionProvider).value;
        final refresh = session?.refreshToken ?? '';
        if (status != 401 || options.extra['retried'] == true || refresh.isEmpty || session == null) {
          handler.next(error);
          return;
        }
        try {
          final next = await _refreshSession(refresh);
          await ref.read(sessionProvider.notifier).save(
                accessToken: next.accessToken,
                refreshToken: next.refreshToken,
                role: session.role,
                username: session.username,
                displayName: session.displayName,
              );
          options.extra['retried'] = true;
          options.headers['Authorization'] = 'Bearer ${next.accessToken}';
          handler.resolve(await dio.fetch(options));
        } catch (_) {
          handler.next(error);
        }
      },
    ),
  );

  return dio;
});

class _RefreshedSession {
  const _RefreshedSession({required this.accessToken, required this.refreshToken});

  final String accessToken;
  final String refreshToken;
}

/// Asks Supabase for a new access token. Uses its own client so a 401 from
/// the Travelhues API cannot recurse through the interceptor above.
Future<_RefreshedSession> _refreshSession(String refreshToken) async {
  final response = await Dio().post<Map<String, dynamic>>(
    '${AppEnv.supabaseUrl}/auth/v1/token?grant_type=refresh_token',
    data: {'refresh_token': refreshToken},
    options: Options(
      headers: {
        'apikey': AppEnv.supabasePublishableKey,
        'Content-Type': 'application/json',
      },
    ),
  );
  final access = response.data?['access_token'] as String?;
  if (access == null || access.isEmpty) {
    throw StateError('Could not refresh the session');
  }
  final rotated = response.data?['refresh_token'] as String?;
  return _RefreshedSession(
    accessToken: access,
    refreshToken: rotated == null || rotated.isEmpty ? refreshToken : rotated,
  );
}

/// Wikimedia only gives its photos to apps that say what they are.
Map<String, String>? photoHeaders(String url) => url.contains('.wikimedia.org/')
    ? const {'User-Agent': 'travel-guide-app/1.0'}
    : null;

String mediaUrl(String path) {
  if (path.isEmpty) return '';
  if (path.startsWith('http://') ||
      path.startsWith('https://') ||
      path.startsWith('blob:') ||
      path.startsWith('data:')) {
    return path;
  }
  return '${AppEnv.apiBaseUrl}$path';
}

String apiErrorMessage(Object error, [String fallback = 'Could not reach Travelhues']) {
  if (error is DioException) {
    final data = error.response?.data;
    if (data is Map && data['message'] != null) {
      final message = data['message'];
      if (message is List) return message.join(' ');
      if (message is String && message.isNotEmpty) return message;
    }
    if (error.type == DioExceptionType.connectionError) {
      return 'Could not reach Travelhues';
    }
  }
  return fallback;
}
