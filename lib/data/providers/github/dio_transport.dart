import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../core/logging/sensitive_redactor.dart';
import 'github_storage_provider.dart';

/// Concrete [GitHubHttpTransport] powered by `dio`.
///
/// Redacts tokens in all error paths and configures `withCredentials` cleanly
/// for browser preview mode via `dio_web_adapter` when running on Web.
class DioGitHubHttpTransport implements GitHubHttpTransport {
  DioGitHubHttpTransport({Dio? dio, bool withCredentials = false})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 20),
              receiveTimeout: const Duration(seconds: 45),
              responseType: ResponseType.bytes,
              validateStatus: (_) => true,
              extra: {'withCredentials': withCredentials},
            ),
          );

  final Dio _dio;

  @override
  Future<HttpResponseData> send({
    required String method,
    required Uri url,
    required Map<String, String> headers,
    Object? body,
  }) async {
    try {
      final resp = await _dio.requestUri<List<int>>(
        url,
        data: body is String ? utf8.encode(body) : body,
        options: Options(
          method: method,
          headers: headers,
          responseType: ResponseType.bytes,
          validateStatus: (_) => true,
        ),
      );
      final rawBytes = resp.data ?? const <int>[];
      final outHeaders = <String, String>{};
      resp.headers.forEach((name, values) {
        if (values.isNotEmpty) {
          outHeaders[name.toLowerCase()] = values.first;
        }
      });
      return HttpResponseData(
        statusCode: resp.statusCode ?? 0,
        bodyBytes: Uint8List.fromList(rawBytes),
        headers: outHeaders,
      );
    } on DioException catch (e) {
      throw GitHubStorageException(
        0,
        SensitiveRedactor.redact(e.message ?? 'Network request failed'),
      );
    }
  }
}
