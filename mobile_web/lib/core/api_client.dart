import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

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

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    if (authToken != null && authToken!.isNotEmpty) 'Authorization': 'Bearer $authToken',
  };

  Future<Map<String, dynamic>> register({
    required String fullName,
    required String email,
    required String password,
    String kennelName = '',
    String akcDivision = 'Division 4 (Midwest)',
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/auth/register'),
      headers: _headers,
      body: jsonEncode({
        'full_name': fullName,
        'email': email,
        'password': password,
        'kennel_name': kennelName,
        'akc_division': akcDivision,
      }),
    );
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Registration failed');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    authToken = data['token'] as String?;
    return data;
  }

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/auth/login'),
      headers: _headers,
      body: jsonEncode({
        'email': email,
        'password': password,
      }),
    );
    if (res.statusCode != 200) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Invalid email or password');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    authToken = data['token'] as String?;
    return data;
  }

  Future<Map<String, dynamic>> fetchCurrentUser() async {
    final res = await http.get(Uri.parse('$baseUrl/auth/me'), headers: _headers);
    if (res.statusCode != 200) throw Exception('Session expired');
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<List<Map<String, dynamic>>> fetchTitles({String? sport}) async {
    final uri = Uri.parse('$baseUrl/rules/titles').replace(
      queryParameters: sport != null && sport.isNotEmpty ? {'sport': sport} : null,
    );
    final res = await http.get(uri, headers: _headers);
    if (res.statusCode != 200) throw Exception('Failed to load titles');
    final list = jsonDecode(res.body) as List<dynamic>;
    return list.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> fetchRoadmap(String targetCode) async {
    final res = await http.get(Uri.parse('$baseUrl/rules/roadmap/$targetCode'), headers: _headers);
    if (res.statusCode != 200) throw Exception('Failed to load roadmap');
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> calculatePoints({
    required String division,
    required String breed,
    required String sex,
    required int dogsDefeated,
  }) async {
    final uri = Uri.parse('$baseUrl/rules/points').replace(queryParameters: {
      'division': division,
      'breed': breed,
      'sex': sex,
      'defeated': dogsDefeated.toString(),
    });
    final res = await http.get(uri, headers: _headers);
    if (res.statusCode != 200) throw Exception('Failed to calculate points');
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> submitRingsideLog({
    required String dogId,
    required String eventName,
    required String sport,
    required String className,
    required String outcome,
    required int dogsDefeated,
    required String judgeName,
    double score = 0,
    String notes = '',
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/logs'),
      headers: _headers,
      body: jsonEncode({
        'dog_id': dogId,
        'event_name': eventName,
        'sport': sport,
        'class_name': className,
        'outcome': outcome,
        'score': score,
        'dogs_defeated': dogsDefeated,
        'judge_name': judgeName,
        'notes': notes,
      }),
    );
    if (res.statusCode != 200) throw Exception('Failed to submit log');
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<List<Map<String, dynamic>>> discoverTrials({String? sport}) async {
    final uri = Uri.parse('$baseUrl/trials/discover').replace(
      queryParameters: sport != null && sport.isNotEmpty ? {'sport': sport} : null,
    );
    final res = await http.get(uri, headers: _headers);
    if (res.statusCode != 200) throw Exception('Failed to load upcoming trials');
    final list = jsonDecode(res.body) as List<dynamic>;
    return list.cast<Map<String, dynamic>>();
  }

  Future<Map<String, dynamic>> fetchShowSchedule() async {
    final res = await http.get(Uri.parse('$baseUrl/trials/schedule'), headers: _headers);
    if (res.statusCode != 200) throw Exception('Failed to load show schedule');
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> saveScheduledRun(Map<String, dynamic> run) async {
    final res = await http.post(
      Uri.parse('$baseUrl/trials/schedule'),
      headers: _headers,
      body: jsonEncode(run),
    );
    if (res.statusCode != 200) throw Exception('Failed to save scheduled run');
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> fetchOcrQuota({
    required String userKey,
    required String tier,
  }) async {
    final uri = Uri.parse('$baseUrl/ocr/quota').replace(queryParameters: {
      'user_key': userKey,
      'tier': tier,
    });
    final res = await http.get(uri, headers: _headers);
    if (res.statusCode != 200) throw Exception('Failed to check OCR quota');
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> submitOcrScan({
    required String userKey,
    required String tier,
    required String rawText,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/ocr/scan'),
      headers: _headers,
      body: jsonEncode({
        'user_key': userKey,
        'tier': tier,
        'raw_text': rawText,
      }),
    );
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    if (res.statusCode == 402) {
      throw Exception(data['error'] ?? 'Monthly OCR scan limit reached');
    }
    if (res.statusCode != 200) {
      throw Exception('OCR scan failed');
    }
    return data;
  }

  Future<JsonObj> requestPasswordReset({required String email}) async {
    final res = await http.post(
      Uri.parse('$baseUrl/auth/forgot-password'),
      headers: _headers,
      body: jsonEncode({'email': email}),
    );
    if (res.statusCode != 200) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Could not request reset code');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/auth/reset-password'),
      headers: _headers,
      body: jsonEncode({
        'email': email,
        'code': code,
        'new_password': newPassword,
      }),
    );
    if (res.statusCode != 200) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Invalid or expired reset code');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> fetchRosterAndLogs() async {
    final res = await http.get(
      Uri.parse('$baseUrl/dogs'),
      headers: _headers,
    );
    if (res.statusCode != 200) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Failed to load dogs');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> createDog(JsonObj payload) async {
    final res = await http.post(
      Uri.parse('$baseUrl/dogs'),
      headers: _headers,
      body: jsonEncode(payload),
    );
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Failed to create dog');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> updateDog(String dogId, JsonObj payload) async {
    final res = await http.put(
      Uri.parse('$baseUrl/dogs/$dogId'),
      headers: _headers,
      body: jsonEncode(payload),
    );
    if (res.statusCode != 200) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Failed to update dog');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<void> deleteDog(String dogId) async {
    final res = await http.delete(
      Uri.parse('$baseUrl/dogs/$dogId'),
      headers: _headers,
    );
    if (res.statusCode != 200) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Failed to delete dog');
    }
  }

  Future<JsonObj> createShowLog(JsonObj payload) async {
    final res = await http.post(
      Uri.parse('$baseUrl/logs'),
      headers: _headers,
      body: jsonEncode(payload),
    );
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Failed to save show log');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<void> deleteShowLog(String logId) async {
    final res = await http.delete(
      Uri.parse('$baseUrl/logs/$logId'),
      headers: _headers,
    );
    if (res.statusCode != 200) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Failed to delete show log');
    }
  }

  Future<JsonObj> updateSubscriptionTier(String tier) async {
    final res = await http.post(
      Uri.parse('$baseUrl/auth/tier'),
      headers: _headers,
      body: jsonEncode({'tier': tier}),
    );
    if (res.statusCode != 200) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Failed to update subscription');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> importRegistryData({
    required String sourceSystem,
    required String sourceReference,
    required String rawContent,
    String? dogId,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/import/registry'),
      headers: _headers,
      body: jsonEncode({
        'source_system': sourceSystem,
        'source_reference': sourceReference,
        'raw_content': rawContent,
        if (dogId != null && dogId.isNotEmpty) 'dog_id': dogId,
      }),
    );
    if (res.statusCode != 200) {
      throw Exception('Registry import failed (${res.statusCode})');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> createHealthRecord(JsonObj payload) async {
    final res = await http.post(
      Uri.parse('$baseUrl/health-records'),
      headers: _headers,
      body: jsonEncode(payload),
    );
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Failed to save health record');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<List<JsonObj>> fetchHeatCycles(String dogId) async {
    final uri = Uri.parse('$baseUrl/heat-cycles').replace(queryParameters: {'dog_id': dogId});
    final res = await http.get(uri, headers: _headers);
    if (res.statusCode != 200) throw Exception('Failed to load heat cycles');
    return (jsonDecode(res.body) as List<dynamic>).cast<JsonObj>();
  }

  Future<JsonObj> createHeatCycle(JsonObj payload) async {
    final res = await http.post(
      Uri.parse('$baseUrl/heat-cycles'),
      headers: _headers,
      body: jsonEncode(payload),
    );
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception('Failed to log heat cycle');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> addProgesteroneLog(String cycleId, JsonObj payload) async {
    final res = await http.post(
      Uri.parse('$baseUrl/heat-cycles/$cycleId/progesterone'),
      headers: _headers,
      body: jsonEncode(payload),
    );
    if (res.statusCode != 200) throw Exception('Failed to save progesterone test');
    return jsonDecode(res.body) as JsonObj;
  }

  Future<List<JsonObj>> fetchLitters() async {
    final res = await http.get(Uri.parse('$baseUrl/litters'), headers: _headers);
    if (res.statusCode != 200) throw Exception('Failed to load litters');
    return (jsonDecode(res.body) as List<dynamic>).cast<JsonObj>();
  }

  Future<JsonObj> createLitter(JsonObj payload) async {
    final res = await http.post(
      Uri.parse('$baseUrl/litters'),
      headers: _headers,
      body: jsonEncode(payload),
    );
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception('Failed to create litter');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> addPuppyBuyer(String litterId, JsonObj payload) async {
    final res = await http.post(
      Uri.parse('$baseUrl/litters/$litterId/puppies'),
      headers: _headers,
      body: jsonEncode(payload),
    );
    if (res.statusCode != 201 && res.statusCode != 200) {
      throw Exception('Failed to add puppy buyer');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> composeLitterGreeting({
    required String litterId,
    required String greetingType,
    required String kennelName,
    String customNote = '',
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/litters/$litterId/compose-greeting'),
      headers: _headers,
      body: jsonEncode({
        'greeting_type': greetingType,
        'kennel_name': kennelName,
        'custom_note': customNote,
      }),
    );
    if (res.statusCode != 200) {
      throw Exception('Failed to generate greeting card');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> fetchBillingStatus() async {
    final res = await http.get(Uri.parse('$baseUrl/billing/status'), headers: _headers);
    if (res.statusCode != 200) throw Exception('Failed to load billing status');
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> startAutoRenewTrial({
    required String tier,
    required String billingCycle,
    required String cardLast4,
    String cardBrand = 'Visa',
    required bool agreedToTerms,
    required bool agreedToAutoRenew,
    String tosVersion = '2026-12-03',
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/billing/start-trial'),
      headers: _headers,
      body: jsonEncode({
        'tier': tier,
        'billing_cycle': billingCycle,
        'card_last4': cardLast4,
        'card_brand': cardBrand,
        'agreed_to_terms': agreedToTerms,
        'agreed_to_auto_renew': agreedToAutoRenew,
        'tos_version': tosVersion,
      }),
    );
    if (res.statusCode != 200) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Failed to start trial subscription');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> cancelAutoRenewSubscription() async {
    final res = await http.post(Uri.parse('$baseUrl/billing/cancel'), headers: _headers);
    if (res.statusCode != 200) throw Exception('Failed to cancel subscription');
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> resumeAutoRenewSubscription() async {
    final res = await http.post(Uri.parse('$baseUrl/billing/resume'), headers: _headers);
    if (res.statusCode != 200) throw Exception('Failed to resume subscription');
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> fetchUrlAndImport({
    required String url,
    required String sourceSystem,
    String? dogId,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/import/fetch-url'),
      headers: _headers,
      body: jsonEncode({
        'url': url,
        'source_system': sourceSystem,
        if (dogId != null && dogId.isNotEmpty) 'dog_id': dogId,
      }),
    );
    if (res.statusCode != 200) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Could not fetch URL');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> aiDiscoverTrials({
    required String originLocation,
    double? userLat,
    double? userLng,
    required String state,
    required int maxMiles,
    required String scope,
    String? sport,
    required List<JsonObj> dogs,
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/trials/ai-discover'),
      headers: _headers,
      body: jsonEncode({
        'origin_location': originLocation,
        'user_lat': ?userLat,
        'user_lng': ?userLng,
        'state': state,
        'max_miles': maxMiles,
        'scope': scope,
        if (sport != null && sport.isNotEmpty) 'sport': sport,
        'dogs': dogs,
      }),
    );
    if (res.statusCode != 200) {
      throw Exception('Failed to run AI event discovery');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<List<JsonObj>> fetchHealthRecords({String? dogId}) async {
    final uri = Uri.parse('$baseUrl/health-records').replace(
      queryParameters: dogId != null && dogId.isNotEmpty ? {'dog_id': dogId} : null,
    );
    final res = await http.get(uri, headers: _headers);
    if (res.statusCode != 200) {
      throw Exception('Failed to load health records');
    }
    final list = jsonDecode(res.body) as List<dynamic>;
    return list.cast<JsonObj>();
  }
  Future<void> deleteHealthRecord(String id) async {
    final res = await http.delete(
      Uri.parse('$baseUrl/health-records/$id'),
      headers: _headers,
    );
    if (res.statusCode != 200) {
      throw Exception('Failed to delete health record');
    }
  }

  Future<Map<String, dynamic>> fetchSocialLinks({
    required String scope,
    required String targetId,
  }) async {
    final uri = Uri.parse('$baseUrl/social/links').replace(queryParameters: {
      'scope': scope,
      'id': targetId,
    });
    final res = await http.get(uri, headers: _headers);
    if (res.statusCode != 200) throw Exception('Failed to load social links');
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> saveSocialLinks({
    required String scope,
    required String targetId,
    required bool fallbackToKennelSocial,
    required Map<String, String> links,
  }) async {
    final res = await http.put(
      Uri.parse('$baseUrl/social/links'),
      headers: _headers,
      body: jsonEncode({
        'scope': scope,
        'target_id': targetId,
        'fallback_to_kennel_social': fallbackToKennelSocial,
        'links': links,
      }),
    );
    if (res.statusCode != 200) throw Exception('Failed to save social links');
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> createCanvaSocialPost({
    String userKey = 'default',
    required String dogName,
    required String registeredName,
    required String titleCode,
    required String titleName,
    required String statsSummary,
    required String kennelName,
    required String platform,
    required Map<String, String> links,
    String canvaToken = '',
  }) async {
    final res = await http.post(
      Uri.parse('$baseUrl/social/canva/create-post'),
      headers: _headers,
      body: jsonEncode({
        'user_key': userKey,
        'dog_name': dogName,
        'registered_name': registeredName,
        'title_code': titleCode,
        'title_name': titleName,
        'stats_summary': statsSummary,
        'kennel_name': kennelName,
        'platform': platform,
        'links': links,
        if (canvaToken.isNotEmpty) 'canva_token': canvaToken,
      }),
    );
    if (res.statusCode != 200) throw Exception('Failed to prepare Canva post');
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<List<JsonObj>> fetchDogGoals(String dogId) async {
    final res = await http.get(
      Uri.parse('$baseUrl/dogs/$dogId/goals'),
      headers: _headers,
    );
    if (res.statusCode >= 400) throw Exception(res.body);
    final decoded = jsonDecode(res.body) as JsonObj;
    return ((decoded['goals'] as List<dynamic>?) ?? []).cast<JsonObj>();
  }

  Future<JsonObj> addDogGoal(String dogId, JsonObj payload) async {
    final res = await http.post(
      Uri.parse('$baseUrl/dogs/$dogId/goals'),
      headers: _headers,
      body: jsonEncode(payload),
    );
    if (res.statusCode >= 400) throw Exception(res.body);
    return jsonDecode(res.body) as JsonObj;
  }

  Future<void> deleteDogGoal(String dogId, String goalId) async {
    final res = await http.delete(
      Uri.parse('$baseUrl/dogs/$dogId/goals/$goalId'),
      headers: _headers,
    );
    if (res.statusCode >= 400) throw Exception(res.body);
  }

  Future<Map<String, dynamic>> fetchAllDogExtras() async {
    final res = await http.get(
      Uri.parse('$baseUrl/dogs-extras'),
      headers: _headers,
    );
    if (res.statusCode >= 400) return {};
    final decoded = jsonDecode(res.body) as JsonObj;
    return (decoded['extras'] as Map<String, dynamic>?) ?? {};
  }

  Future<void> updateDogExtras(String dogId, JsonObj payload) async {
    final res = await http.put(
      Uri.parse('$baseUrl/dogs/$dogId/extras'),
      headers: _headers,
      body: jsonEncode(payload),
    );
    if (res.statusCode >= 400) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Failed to save dog photo & socials');
    }
  }

  Future<List<JsonObj>> fetchShowAlbum(String dogId, {String logKey = ''}) async {
    final uri = Uri.parse('$baseUrl/dogs/$dogId/album').replace(
      queryParameters: logKey.isNotEmpty ? {'log_key': logKey} : null,
    );
    final res = await http.get(uri, headers: _headers);
    if (res.statusCode >= 400) throw Exception(res.body);
    final decoded = jsonDecode(res.body) as JsonObj;
    return ((decoded['items'] as List<dynamic>?) ?? []).cast<JsonObj>();
  }

  Future<JsonObj> uploadShowAlbumItem(String dogId, JsonObj payload) async {
    final res = await http.post(
      Uri.parse('$baseUrl/dogs/$dogId/album'),
      headers: _headers,
      body: jsonEncode(payload),
    );
    if (res.statusCode >= 400) throw Exception(res.body);
    return jsonDecode(res.body) as JsonObj;
  }

  Future<void> deleteShowAlbumItem(String dogId, String itemId) async {
    final res = await http.delete(
      Uri.parse('$baseUrl/dogs/$dogId/album/$itemId'),
      headers: _headers,
    );
    if (res.statusCode >= 400) throw Exception(res.body);
  }

  Future<JsonObj> saveQuickLogEntry(JsonObj payload) async {
    final res = await http.post(
      Uri.parse('$baseUrl/logs'),
      headers: _headers,
      body: jsonEncode(payload),
    );
    if (res.statusCode >= 400) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Failed to save show log');
    }
    return jsonDecode(res.body) as JsonObj;
  }
}