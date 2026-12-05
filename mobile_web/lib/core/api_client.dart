import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

export 'api/auth_billing_api.dart';
export 'api/dogs_roster_api.dart';
export 'api/health_heat_api.dart';
export 'api/logs_album_api.dart';
export 'api/rules_trials_api.dart';
export 'api/import_ocr_api.dart';
export 'api/social_kennel_api.dart';

typedef JsonObj = Map<String, dynamic>;

class TitleQuestApi {
  String? authToken;

  TitleQuestApi({this.authToken});

  static const String _envApiUrl = String.fromEnvironment('API_BASE_URL');

  static String get baseUrl {
    if (_envApiUrl.isNotEmpty) return _envApiUrl;
    if (kIsWeb) return 'http://localhost:8080/api/v1';
    if (defaultTargetPlatform == TargetPlatform.android) {
      return 'http://10.0.2.2:8080/api/v1';
    }
    return 'http://localhost:8080/api/v1';
  }

  Map<String, String> get headers => {
        'Content-Type': 'application/json',
        if (authToken != null && authToken!.isNotEmpty) 'Authorization': 'Bearer $authToken',
      };

  Future<JsonObj> getJson(
    String path, {
    Map<String, String>? query,
    String? errorMsg,
    bool useBodyError = false,
  }) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    final res = await http.get(uri, headers: headers);
    if (res.statusCode != 200) {
      if (useBodyError && res.body.isNotEmpty) throw Exception(res.body);
      throw Exception(errorMsg ?? 'GET $path failed (${res.statusCode})');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<List<JsonObj>> getJsonList(
    String path, {
    Map<String, String>? query,
    String? errorMsg,
  }) async {
    final uri = Uri.parse('$baseUrl$path').replace(queryParameters: query);
    final res = await http.get(uri, headers: headers);
    if (res.statusCode != 200) {
      throw Exception(errorMsg ?? 'GET $path failed (${res.statusCode})');
    }
    return (jsonDecode(res.body) as List<dynamic>).cast<JsonObj>();
  }

  Future<JsonObj> postJson(
    String path,
    JsonObj body, {
    bool allowCreated = false,
    String? errorMsg,
    bool useBodyError = false,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl$path'),
      headers: headers,
      body: jsonEncode(body),
    );
    final ok = res.statusCode == 200 || (allowCreated && res.statusCode == 201);
    if (!ok) {
      if (useBodyError && res.body.isNotEmpty) throw Exception(res.body);
      throw Exception(errorMsg ?? 'POST $path failed (${res.statusCode})');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> putJson(
    String path,
    JsonObj body, {
    String? errorMsg,
    bool useBodyError = false,
  }) async {
    final res = await http.put(
      Uri.parse('$baseUrl$path'),
      headers: headers,
      body: jsonEncode(body),
    );
    if (res.statusCode != 200) {
      if (useBodyError && res.body.isNotEmpty) throw Exception(res.body);
      throw Exception(errorMsg ?? 'PUT $path failed (${res.statusCode})');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<void> deleteReq(
    String path, {
    String? errorMsg,
    bool useBodyError = false,
  }) async {
    final res = await http.delete(Uri.parse('$baseUrl$path'), headers: headers);
    if (res.statusCode != 200) {
      if (useBodyError && res.body.isNotEmpty) throw Exception(res.body);
      throw Exception(errorMsg ?? 'DELETE $path failed (${res.statusCode})');
    }
  }

  Future<Map<String, dynamic>> fetchCanvaStatus({String userKey = 'default'}) async {
    final uri = Uri.parse('$baseUrl/social/canva/status').replace(
      queryParameters: {'user_key': userKey},
    );
    final res = await http.get(uri, headers: headers);
    if (res.statusCode != 200) throw Exception('Failed to check Canva status');
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchCanvaAuthUrl({String userKey = 'default'}) async {
    final uri = Uri.parse('$baseUrl/social/canva/auth-url').replace(
      queryParameters: {'user_key': userKey},
    );
    final res = await http.get(uri, headers: headers);
    final decoded = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode != 200) {
      throw Exception((decoded['error'] ?? 'Canva Connect not configured').toString());
    }
    return decoded;
  }
}