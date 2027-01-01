import 'dart:convert';
import 'package:http/http.dart' as http;
import '../api_client.dart';

extension DogsRosterApi on TitleQuestApi {
  Future<JsonObj> fetchRosterAndLogs() =>
      getJson('/dogs', errorMsg: 'Failed to load dogs', useBodyError: true);

  Future<JsonObj> createDog(JsonObj payload) =>
      postJson('/dogs', payload, allowCreated: true, errorMsg: 'Failed to create dog', useBodyError: true);

  Future<JsonObj> updateDog(String dogId, JsonObj payload) =>
      putJson('/dogs/$dogId', payload, errorMsg: 'Failed to update dog', useBodyError: true);

  Future<void> deleteDog(String dogId) =>
      deleteReq('/dogs/$dogId', errorMsg: 'Failed to delete dog', useBodyError: true);

  Future<List<JsonObj>> fetchDogGoals(String dogId) async {
    final res = await http.get(
      Uri.parse('${TitleQuestApi.baseUrl}/dogs/$dogId/goals'),
      headers: headers,
    );
    if (res.statusCode >= 400) throw Exception(res.body);
    final decoded = jsonDecode(res.body) as JsonObj;
    return ((decoded['goals'] as List<dynamic>?) ?? []).cast<JsonObj>();
  }

  Future<JsonObj> addDogGoal(String dogId, JsonObj payload) async {
    final res = await http.post(
      Uri.parse('${TitleQuestApi.baseUrl}/dogs/$dogId/goals'),
      headers: headers,
      body: jsonEncode(payload),
    );
    if (res.statusCode >= 400) throw Exception(res.body);
    return jsonDecode(res.body) as JsonObj;
  }

  Future<void> deleteDogGoal(String dogId, String goalId) async {
    final res = await http.delete(
      Uri.parse('${TitleQuestApi.baseUrl}/dogs/$dogId/goals/$goalId'),
      headers: headers,
    );
    if (res.statusCode >= 400) throw Exception(res.body);
  }

  Future<Map<String, dynamic>> fetchAllDogExtras() async {
    final res = await http.get(
      Uri.parse('${TitleQuestApi.baseUrl}/dogs-extras'),
      headers: headers,
    );
    if (res.statusCode >= 400) return {};
    final decoded = jsonDecode(res.body) as JsonObj;
    return (decoded['extras'] as Map<String, dynamic>?) ?? {};
  }

  Future<void> updateDogExtras(String dogId, JsonObj payload) async {
    final res = await http.put(
      Uri.parse('${TitleQuestApi.baseUrl}/dogs/$dogId/extras'),
      headers: headers,
      body: jsonEncode(payload),
    );
    if (res.statusCode >= 400) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Failed to save dog photo & socials');
    }
  }

  Future<JsonObj> fetchDogQuickLook(String dogId) async {
    final res = await http.get(
      Uri.parse('${TitleQuestApi.baseUrl}/dogs/$dogId/quick-look'),
      headers: headers,
    );
    if (res.statusCode >= 400) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Failed to load quick look profile');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> updateDogQuickLook(String dogId, JsonObj payload) async {
    final res = await http.put(
      Uri.parse('${TitleQuestApi.baseUrl}/dogs/$dogId/quick-look'),
      headers: headers,
      body: jsonEncode(payload),
    );
    if (res.statusCode >= 400) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Failed to save quick look profile');
    }
    return jsonDecode(res.body) as JsonObj;
  }
}