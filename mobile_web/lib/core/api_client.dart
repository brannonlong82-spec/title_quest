import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class TitleQuestApi {
  String? authToken;

  TitleQuestApi({this.authToken});

  static String get baseUrl {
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
}
