import 'dart:convert';
import 'package:http/http.dart' as http;
import '../api_client.dart';

extension LogsAlbumApi on TitleQuestApi {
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
  }) =>
      postJson(
        '/logs',
        {
          'dog_id': dogId,
          'event_name': eventName,
          'sport': sport,
          'class_name': className,
          'outcome': outcome,
          'score': score,
          'dogs_defeated': dogsDefeated,
          'judge_name': judgeName,
          'notes': notes,
        },
        errorMsg: 'Failed to submit log',
      );

  Future<JsonObj> createShowLog(JsonObj payload) =>
      postJson(
        '/logs',
        payload,
        allowCreated: true,
        errorMsg: 'Failed to save show log',
        useBodyError: true,
      );

  Future<void> deleteShowLog(String logId) =>
      deleteReq('/logs/$logId', errorMsg: 'Failed to delete show log', useBodyError: true);

  Future<JsonObj> saveQuickLogEntry(JsonObj payload) async {
    final res = await http.post(
      Uri.parse('${TitleQuestApi.baseUrl}/logs'),
      headers: headers,
      body: jsonEncode(payload),
    );
    if (res.statusCode >= 400) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Failed to save show log');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> updateShowLogEntry(String logId, JsonObj payload) async {
    final res = await http.put(
      Uri.parse('${TitleQuestApi.baseUrl}/logs/$logId'),
      headers: headers,
      body: jsonEncode(payload),
    );
    if (res.statusCode >= 400) {
      throw Exception(res.body.isNotEmpty ? res.body : 'Failed to update show log');
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<List<JsonObj>> fetchShowAlbum(String dogId, {String logKey = ''}) async {
    final uri = Uri.parse('${TitleQuestApi.baseUrl}/dogs/$dogId/album').replace(
      queryParameters: logKey.isNotEmpty ? {'log_key': logKey} : null,
    );
    final res = await http.get(uri, headers: headers);
    if (res.statusCode >= 400) throw Exception(res.body);
    final decoded = jsonDecode(res.body) as JsonObj;
    return ((decoded['items'] as List<dynamic>?) ?? []).cast<JsonObj>();
  }

  Future<JsonObj> uploadShowAlbumItem(String dogId, JsonObj payload) async {
    final res = await http.post(
      Uri.parse('${TitleQuestApi.baseUrl}/dogs/$dogId/album'),
      headers: headers,
      body: jsonEncode(payload),
    );
    if (res.statusCode >= 400) throw Exception(res.body);
    return jsonDecode(res.body) as JsonObj;
  }

  Future<void> deleteShowAlbumItem(String dogId, String itemId) async {
    final res = await http.delete(
      Uri.parse('${TitleQuestApi.baseUrl}/dogs/$dogId/album/$itemId'),
      headers: headers,
    );
    if (res.statusCode >= 400) throw Exception(res.body);
  }
}