import 'dart:convert';
import 'package:http/http.dart' as http;
import '../api_client.dart';

extension ImportOcrApi on TitleQuestApi {
  Future<JsonObj> importRegistryData({
    required String sourceSystem,
    required String sourceReference,
    required String rawContent,
    String? dogId,
  }) =>
      postJson(
        '/import/registry',
        {
          'source_system': sourceSystem,
          'source_reference': sourceReference,
          'raw_content': rawContent,
          if (dogId != null && dogId.isNotEmpty) 'dog_id': dogId,
        },
      );

  Future<JsonObj> fetchUrlAndImport({
    required String url,
    required String sourceSystem,
    String? dogId,
  }) =>
      postJson(
        '/import/fetch-url',
        {
          'url': url,
          'source_system': sourceSystem,
          if (dogId != null && dogId.isNotEmpty) 'dog_id': dogId,
        },
        errorMsg: 'Could not fetch URL',
        useBodyError: true,
      );

  Future<Map<String, dynamic>> fetchOcrQuota({
    required String userKey,
    required String tier,
  }) =>
      getJson(
        '/ocr/quota',
        query: {
          'user_key': userKey,
          'tier': tier,
        },
        errorMsg: 'Failed to check OCR quota',
      );

  Future<Map<String, dynamic>> submitOcrScan({
    required String userKey,
    required String tier,
    required String rawText,
    String? imageBase64,
    String? mimeType,
  }) async {
    final res = await http.post(
      Uri.parse('${TitleQuestApi.baseUrl}/ocr/scan'),
      headers: headers,
      body: jsonEncode({
        'user_key': userKey,
        'tier': tier,
        'raw_text': rawText,
        if (imageBase64 != null && imageBase64.isNotEmpty) 'image_base64': imageBase64,
        if (mimeType != null && mimeType.isNotEmpty) 'mime_type': mimeType,
      }),
    );

    final trimmed = res.body.trim();
    if (trimmed.isEmpty || trimmed.startsWith('<') || trimmed.startsWith('!DOCTYPE')) {
      throw Exception(
        'OCR endpoint returned HTML/non-JSON (HTTP ${res.statusCode}) from ${TitleQuestApi.baseUrl}/ocr/scan.',
      );
    }

    final data = jsonDecode(trimmed) as Map<String, dynamic>;
    if (res.statusCode == 402) {
      throw Exception(data['error'] ?? 'Monthly OCR scan limit reached');
    }
    if (res.statusCode != 200) {
      throw Exception((data['error'] ?? 'OCR scan failed (${res.statusCode})').toString());
    }
    return data;
  }
}