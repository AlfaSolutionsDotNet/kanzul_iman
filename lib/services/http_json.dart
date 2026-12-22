import 'dart:convert';
import 'dart:io';

Future<Map<String, dynamic>> fetchJson(Uri url, {HttpClient? client}) async {
  final connection =
      client ?? (HttpClient()..connectionTimeout = const Duration(seconds: 12));
  try {
    final request = await connection
        .getUrl(url)
        .timeout(const Duration(seconds: 15));
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final response = await request.close().timeout(const Duration(seconds: 15));
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('Request returned ${response.statusCode}', uri: url);
    }
    return jsonDecode(
      await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 15)),
    ) as Map<String, dynamic>;
  } finally {
    if (client == null) connection.close(force: true);
  }
}
