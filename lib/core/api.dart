import 'dart:convert';
import 'dart:io';
import 'dart:async';
import 'package:http/http.dart' as http;

class ApiException implements Exception {
  final String message;
  final int? statusCode;
  ApiException(this.message, [this.statusCode]);
  @override
  String toString() => message;
}

class Api {
  Api._();
  static final Api instance = Api._();
  static const String serverBaseUrl = 'https://nobat.hajipourtechnicalservices.ir';
  String get baseUrl => serverBaseUrl;
  final http.Client _client = http.Client();

  // آدرس سرور بخشی از نسخه رسمی برنامه است و برای کاربر قابل تغییر نیست.
  Future<void> loadBaseUrl() async {}

  Uri _uri(String path, [Map<String, String>? query]) {
    final u = Uri.parse('$serverBaseUrl/$path');
    return query == null ? u : u.replace(queryParameters: query);
  }

  Future<http.Response> _getWithRetry(Uri uri, {Map<String, String>? headers}) async {
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        return await _client.get(uri, headers: headers).timeout(const Duration(seconds: 18));
      } on http.ClientException {
        if (attempt == 0) await Future<void>.delayed(const Duration(milliseconds: 700));
      } on SocketException {
        if (attempt == 0) await Future<void>.delayed(const Duration(milliseconds: 700));
      } on HttpException {
        if (attempt == 0) await Future<void>.delayed(const Duration(milliseconds: 700));
      } on TimeoutException {
        if (attempt == 0) await Future<void>.delayed(const Duration(milliseconds: 700));
      } on HandshakeException {
        if (attempt == 0) await Future<void>.delayed(const Duration(milliseconds: 700));
      }
    }
    throw ApiException('اتصال اینترنت برقرار نیست. لطفاً اتصال اینترنت گوشی خود را بررسی کنید و دوباره تلاش کنید.');
  }

  Map<String, String> _headers({bool json = false}) {
    return {
      if (json) 'Content-Type': 'application/json; charset=utf-8',
      'Accept': 'application/json',
    };
  }

  dynamic _decode(http.Response r) {
    dynamic data;
    try { data = jsonDecode(utf8.decode(r.bodyBytes)); }
    catch (_) { throw ApiException('پاسخ سرور قابل‌خواندن نیست.', r.statusCode); }
    if (r.statusCode < 200 || r.statusCode >= 300) {
      final msg = data is Map ? (data['error'] ?? data['message']) : null;
      throw ApiException(msg?.toString() ?? 'خطای ارتباط با سرور (${r.statusCode})', r.statusCode);
    }
    if (data is Map && data['status'] == 'error') {
      throw ApiException((data['error'] ?? 'درخواست ناموفق بود.').toString(), r.statusCode);
    }
    return data;
  }

  Future<http.Response> rawGet(Uri uri) async {
    return _getWithRetry(uri, headers: {'Accept': 'application/vnd.github+json'});
  }

  Future<Map<String, dynamic>> getPublicConfig() async {
    final r = await _getWithRetry(_uri('public_config.php'), headers: _headers());
    final d = _decode(r);
    return Map<String, dynamic>.from(d as Map);
  }

  Future<Map<String, dynamic>> getQueue(String date) async {
    final r = await _getWithRetry(_uri('api.php', {'action': 'get_queue', 'date': date}), headers: _headers());
    return Map<String, dynamic>.from(_decode(r) as Map);
  }

  Future<Map<String, dynamic>> createBooking(Map<String, dynamic> body) async {
    try {
      final r = await _client.post(_uri('api.php'), headers: _headers(json: true), body: jsonEncode(body)).timeout(const Duration(seconds: 30));
      return Map<String, dynamic>.from(_decode(r) as Map);
    } on http.ClientException {
      throw ApiException('اتصال اینترنت برقرار نیست. لطفاً اتصال اینترنت گوشی خود را بررسی کنید و دوباره تلاش کنید.');
    } on SocketException {
      throw ApiException('اتصال اینترنت برقرار نیست. لطفاً اتصال اینترنت گوشی خود را بررسی کنید و دوباره تلاش کنید.');
    } on HttpException {
      throw ApiException('ارتباط با سرور برقرار نشد. لطفاً اینترنت خود را بررسی کنید و دوباره تلاش کنید.');
    } on TimeoutException {
      throw ApiException('پاسخ سرور بیش از حد طول کشید. لطفاً دوباره تلاش کنید.');
    } on HandshakeException {
      throw ApiException('ارتباط امن با سرور برقرار نشد. لطفاً کمی بعد دوباره تلاش کنید.');
    }
  }

  Future<String> reverseLocation(double lat, double lng) async {
    final r = await _client.post(
      _uri('api.php', {'action': 'balad_reverse'}),
      headers: _headers(json: true),
      body: jsonEncode({'lat': lat, 'lng': lng}),
    ).timeout(const Duration(seconds: 20));
    final d = Map<String, dynamic>.from(_decode(r) as Map);
    final address = (d['address'] ?? '').toString().trim();
    if (address.isEmpty) throw ApiException('نشانی این موقعیت پیدا نشد.');
    return address;
  }

}
