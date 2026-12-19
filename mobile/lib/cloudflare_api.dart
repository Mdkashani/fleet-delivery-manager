import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_background_service/flutter_background_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String peykApiUrl = String.fromEnvironment(
  'CLOUDFLARE_API_URL',
  defaultValue: 'https://peyk-api-staging.mostafa-d-kashani.workers.dev',
);

bool isApprovedEarning(dynamic value) => value == true || value == 1 || value == '1';

List<String> filterGpsQueueForShift(List<String> queue, String shiftId) {
  final filtered = <String>[];
  for (final raw in queue) {
    try {
      final item = jsonDecode(raw);
      if (item is Map && item['shift_id']?.toString() == shiftId) {
        filtered.add(raw);
      }
    } catch (_) {
      // Invalid persisted entries are discarded rather than blocking new GPS.
    }
  }
  return filtered;
}

class PeykSession {
  const PeykSession(this.accessToken);
  final String accessToken;
}

class PeykAuth {
  PeykAuth(this.api);

  final PeykApi api;
  Map<String, dynamic>? currentUser;
  PeykSession? currentSession;

  static final ValueNotifier<bool> signedIn = ValueNotifier<bool>(false);

  Future<void> restore() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('peyk_access_token');
    if (token == null || token.isEmpty) {
      signedIn.value = false;
      return;
    }
    currentSession = PeykSession(token);
    try {
      final result = await api.request('/auth/me', token: token);
      currentUser = Map<String, dynamic>.from(result['user'] as Map);
      if (currentUser?['role'] != 'courier') {
        await signOut();
        return;
      }
      signedIn.value = true;
    } catch (_) {
      await signOut();
    }
  }

  Future<void> signInWithPassword({
    required String phone,
    required String password,
  }) async {
    final result = await api.request(
      '/auth/login',
      method: 'POST',
      body: {'username': phone, 'password': password},
      authenticated: false,
    );
    final token = result['access_token']?.toString() ?? '';
    if (token.isEmpty || result['user'] is! Map) {
      throw Exception('پاسخ ورود از سرور معتبر نیست.');
    }
    final loginUser = Map<String, dynamic>.from(result['user'] as Map);
    if (loginUser['role'] != 'courier') {
      try {
        await api.request('/auth/logout', method: 'POST', token: token, body: const {});
      } catch (_) {}
      throw Exception('این اپلیکیشن فقط برای حساب پیک مجاز است.');
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('peyk_access_token', token);
    await prefs.setString('peyk_session_user', jsonEncode(result['user']));
    currentSession = PeykSession(token);
    currentUser = Map<String, dynamic>.from(result['user'] as Map);
    signedIn.value = true;
  }

  Future<void> signOut() async {
    try {
      FlutterBackgroundService().invoke('stop');
    } catch (_) {}
    final token = currentSession?.accessToken;
    if (token != null && token.isNotEmpty) {
      try {
        await api.request('/auth/logout', method: 'POST', token: token, body: const {});
      } catch (_) {}
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('peyk_access_token');
    await prefs.remove('peyk_session_user');
    await prefs.remove('tracking_shift_id');
    await prefs.remove('tracking_driver_id');
    await prefs.remove('gps_queue');
    currentSession = null;
    currentUser = null;
    signedIn.value = false;
  }
}

class PeykApi {
  PeykApi({String baseUrl = peykApiUrl}) : baseUrl = baseUrl.replaceFirst(RegExp(r'/+$'), '');

  final String baseUrl;
  late final PeykAuth auth = PeykAuth(this);

  Future<Map<String, dynamic>> request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    String? token,
    bool authenticated = true,
  }) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.openUrl(method, Uri.parse('$baseUrl$path'));
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      final activeToken = token ?? (authenticated ? auth.currentSession?.accessToken : null);
      if (activeToken != null && activeToken.isNotEmpty) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $activeToken');
      }
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.add(utf8.encode(jsonEncode(body)));
      }
      final response = await request.close().timeout(const Duration(seconds: 15));
      final raw = await utf8.decoder.bind(response).join().timeout(const Duration(seconds: 15));
      final decoded = raw.isEmpty ? <String, dynamic>{} : jsonDecode(raw);
      final payload = decoded is Map<String, dynamic> ? decoded : <String, dynamic>{'data': decoded};
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final error = payload['error'];
        final message = error is Map ? error['message'] : error;
        throw Exception(message?.toString() ?? 'ارتباط با سرور ناموفق بود (${response.statusCode}).');
      }
      if (payload['error'] != null) {
        final error = payload['error'];
        final message = error is Map ? error['message'] : error;
        throw Exception(message?.toString() ?? 'عملیات ناموفق بود.');
      }
      return payload;
    } finally {
      client.close(force: true);
    }
  }

  QueryBuilder from(String table) => QueryBuilder(this, table);

  Future<dynamic> rpc(String name, {Map<String, dynamic> params = const {}}) async {
    final result = await request('/rpc', method: 'POST', body: {'name': name, 'params': params});
    return result['data'];
  }
}

class QueryBuilder implements Future<List<Map<String, dynamic>>> {
  QueryBuilder(this.api, this.table);

  final PeykApi api;
  final String table;
  String selection = '*';
  final List<Map<String, dynamic>> filters = [];
  final List<Map<String, dynamic>> sorting = [];
  int maxRows = 100;

  QueryBuilder select([String columns = '*']) { selection = columns.isEmpty ? '*' : columns; return this; }
  QueryBuilder eq(String column, dynamic value) { filters.add({'column': column, 'op': 'eq', 'value': value}); return this; }
  QueryBuilder neq(String column, dynamic value) { filters.add({'column': column, 'op': 'neq', 'value': value}); return this; }
  QueryBuilder inFilter(String column, List<dynamic> values) { filters.add({'column': column, 'op': 'in', 'value': values}); return this; }
  QueryBuilder order(String column, {bool ascending = true}) { sorting.add({'column': column, 'ascending': ascending}); return this; }
  QueryBuilder limit(int value) { maxRows = value; return this; }

  Future<Map<String, dynamic>?> maybeSingle() async {
    final result = await api.request('/db/query', method: 'POST', body: {
      'table': table, 'select': selection, 'filters': filters, 'order': sorting,
      'limit': maxRows, 'single': true, 'maybe_single': true,
    });
    final data = result['data'];
    return data == null ? null : Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> single() async {
    final result = await api.request('/db/query', method: 'POST', body: {
      'table': table, 'select': selection, 'filters': filters, 'order': sorting,
      'limit': maxRows, 'single': true,
    });
    if (result['data'] == null) throw Exception('رکورد موردنظر پیدا نشد.');
    return Map<String, dynamic>.from(result['data'] as Map);
  }

  Future<List<Map<String, dynamic>>> execute() async {
    final result = await api.request('/db/query', method: 'POST', body: {
      'table': table, 'select': selection, 'filters': filters, 'order': sorting, 'limit': maxRows,
    });
    final data = result['data'];
    if (data is! List) return <Map<String, dynamic>>[];
    return data.map((row) => Map<String, dynamic>.from(row as Map)).toList();
  }

  @override
  Future<R> then<R>(FutureOr<R> Function(List<Map<String, dynamic>> value) onValue, {Function? onError}) =>
      execute().then(onValue, onError: onError);
  @override
  Future<List<Map<String, dynamic>>> catchError(Function onError, {bool Function(Object error)? test}) =>
      execute().catchError(onError, test: test);
  @override
  Future<List<Map<String, dynamic>>> timeout(Duration timeLimit, {FutureOr<List<Map<String, dynamic>>> Function()? onTimeout}) =>
      execute().timeout(timeLimit, onTimeout: onTimeout);
  @override
  Future<List<Map<String, dynamic>>> whenComplete(FutureOr<void> Function() action) =>
      execute().whenComplete(action);
  @override
  Stream<List<Map<String, dynamic>>> asStream() => execute().asStream();
}
