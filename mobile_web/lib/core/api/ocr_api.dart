import 'dart:convert';
import 'package:http/http.dart' as http;
import '../api_client.dart';

extension OcrApi on TitleQuestApi {
  Future<JsonObj> fetchOcrQuota({
    required String userKey,
    required String tier,
  }) {
    return getJson('/ocr/quota', query: {
      'user_key': userKey,
      'tier': tier,
    });
  }

  Future<JsonObj> submitOcrScan({
    required String userKey,
    required String tier,
    required String rawText,
  }) async {
    final res = await http.post(
      Uri.parse('${TitleQuestApi.baseUrl}/ocr/scan'),
      headers: headers,
      body: jsonEncode({
        'user_key': userKey,
        'tier': tier,
        'raw_text': rawText,
      }),
    );
    final data = jsonDecode(res.body) as JsonObj;
    if (res.statusCode == 402) {
      throw Exception(data['error'] ?? 'Monthly OCR scan limit reached');
    }
    if (res.statusCode != 200) {
      throw Exception('OCR scan failed');
    }
    return data;
  }
}