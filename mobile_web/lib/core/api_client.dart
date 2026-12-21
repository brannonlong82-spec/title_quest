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

  Future<JsonObj> fetchHealthAudit({
    required String dogId,
    String breed = '',
    String akcNumber = '',
    String microchipNumber = '',
  }) async {
    final uri = Uri.parse('$baseUrl/health-records/audit').replace(
      queryParameters: {
        'dog_id': dogId,
        if (breed.trim().isNotEmpty) 'breed': breed.trim(),
        if (akcNumber.trim().isNotEmpty) 'akc_number': akcNumber.trim(),
        if (microchipNumber.trim().isNotEmpty) 'microchip_number': microchipNumber.trim(),
      },
    );
    final res = await http.get(uri, headers: headers);
    if (res.statusCode != 200) {
      throw Exception('Health audit failed (${res.statusCode})');
    }
    return (jsonDecode(res.body) as Map).cast<String, dynamic>();
  }

  Future<JsonObj> extractHealthWithAgent({
    required String dogId,
    String callName = '',
    String breed = '',
    String registeredName = '',
    String akcNumber = '',
    String microchipNumber = '',
    String rawText = '',
    String imageBase64 = '',
    String mimeType = '',
    String sourceSystem = 'health_agent_ocr',
    String sourceReference = '',
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/health-records/agent/extract'),
      headers: headers,
      body: jsonEncode({
        'dog_id': dogId,
        'call_name': callName,
        'breed': breed,
        'registered_name': registeredName,
        'akc_number': akcNumber,
        'microchip_number': microchipNumber,
        'raw_text': rawText,
        'image_base64': imageBase64,
        'mime_type': mimeType,
        'source_system': sourceSystem,
        'source_reference': sourceReference,
      }),
    );
    if (res.statusCode != 200) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Medical extraction failed (${res.statusCode})');
    }
    return (jsonDecode(res.body) as Map).cast<String, dynamic>();
  }

  Future<JsonObj> fetchSocialConnections({required String profileKey}) async {
    final uri = Uri.parse('$baseUrl/social/connections')
        .replace(queryParameters: {'profile_key': profileKey});
    final res = await http.get(uri, headers: headers);
    if (res.statusCode >= 400) throw Exception(res.body);
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> connectBluesky({
    required String profileKey,
    required String handle,
    required String appPassword,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/social/connect/bluesky'),
      headers: headers,
      body: jsonEncode({
        'profile_key': profileKey,
        'handle': handle,
        'app_password': appPassword,
      }),
    );
    if (res.statusCode >= 400) throw Exception(res.body);
    return jsonDecode(res.body) as JsonObj;
  }

  Future<void> disconnectSocialPlatform({
    required String profileKey,
    required String platform,
  }) async {
    final uri = Uri.parse('$baseUrl/social/connections/$platform')
        .replace(queryParameters: {'profile_key': profileKey});
    final res = await http.delete(uri, headers: headers);
    if (res.statusCode >= 400) throw Exception(res.body);
  }

  Future<JsonObj> publishSocialPost({
    required String profileKey,
    required List<String> targets,
    required String caption,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/social/publish'),
      headers: headers,
      body: jsonEncode({
        'profile_key': profileKey,
        'targets': targets,
        'caption': caption,
      }),
    );
    if (res.statusCode >= 400) throw Exception(res.body);
    return jsonDecode(res.body) as JsonObj;
  }

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (authToken != null && authToken!.isNotEmpty) 'Authorization': 'Bearer $authToken',
      };

  // Kennel Workspaces & Memberships
  Future<List<JsonObj>> fetchKennels() async {
    final res = await http.get(
      Uri.parse('$baseUrl/kennels'),
      headers: _headers,
    );
    if (res.statusCode != 200) {
      throw Exception('Failed to load kennels');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final list = (data['kennels'] as List<dynamic>? ?? []);
    return list.cast<JsonObj>();
  }

  Future<JsonObj> createKennel({
    required String name,
    String akcDivision = '',
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/kennels'),
      headers: _headers,
      body: jsonEncode({
        'name': name,
        'akc_division': akcDivision,
      }),
    );
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception('Failed to create kennel');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<List<JsonObj>> fetchKennelMembers(String kennelId) async {
    final res = await http.get(
      Uri.parse('$baseUrl/kennels/$kennelId/members'),
      headers: _headers,
    );
    if (res.statusCode != 200) {
      throw Exception('Failed to load kennel members');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final list = (data['members'] as List<dynamic>? ?? []);
    return list.cast<JsonObj>();
  }

  Future<JsonObj> addKennelMember({
    required String kennelId,
    required String email,
    required String role,
    required bool allDogsAccess,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/kennels/$kennelId/members'),
      headers: _headers,
      body: jsonEncode({
        'email': email,
        'role': role,
        'all_dogs_access': allDogsAccess,
      }),
    );
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Failed to invite member');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<void> removeKennelMember({
    required String kennelId,
    required String userId,
  }) async {
    final res = await http.delete(
      Uri.parse('$baseUrl/kennels/$kennelId/members/$userId'),
      headers: _headers,
    );
    if (res.statusCode != 200) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Failed to remove member');
    }
  }
}