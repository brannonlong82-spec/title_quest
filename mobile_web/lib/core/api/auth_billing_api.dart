import 'dart:convert';
import 'package:http/http.dart' as http;
import '../api_client.dart';

String _extractApiError(String body, String fallback) {
  final trimmed = body.trim();
  if (trimmed.isEmpty) return fallback;
  try {
    final decoded = jsonDecode(trimmed);
    if (decoded is Map<String, dynamic> && decoded['error'] != null) {
      return decoded['error'].toString();
    }
  } catch (_) {}
  return trimmed;
}

extension AuthBillingApi on TitleQuestApi {
  Future<Map<String, dynamic>> register({
    required String fullName,
    required String email,
    required String password,
    String kennelName = '',
    String akcDivision = 'Division 4 (Midwest)',
  }) async {
    final data = await postJson(
      '/auth/register',
      {
        'full_name': fullName,
        'email': email,
        'password': password,
        'kennel_name': kennelName,
        'akc_division': akcDivision,
      },
      allowCreated: true,
      errorMsg: 'Registration failed',
      useBodyError: true,
    );
    authToken = data['token'] as String?;
    return data;
  }

  Future<Map<String, dynamic>> login({
    required String email,
    required String password,
  }) async {
    final data = await postJson(
      '/auth/login',
      {
        'email': email,
        'password': password,
      },
      errorMsg: 'Invalid email or password',
      useBodyError: true,
    );
    authToken = data['token'] as String?;
    return data;
  }

  Future<Map<String, dynamic>> fetchCurrentUser() =>
      getJson('/auth/me', errorMsg: 'Session expired');

  Future<JsonObj> requestPasswordReset({required String email}) =>
      postJson(
        '/auth/forgot-password',
        {'email': email},
        errorMsg: 'Could not request reset code',
        useBodyError: true,
      );

  Future<JsonObj> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  }) =>
      postJson(
        '/auth/reset-password',
        {
          'email': email,
          'code': code,
          'new_password': newPassword,
        },
        errorMsg: 'Invalid or expired reset code',
        useBodyError: true,
      );

  Future<JsonObj> updateSubscriptionTier(String tier) async {
    final res = await http.post(
      Uri.parse('${TitleQuestApi.baseUrl}/auth/tier'),
      headers: headers,
      body: jsonEncode({'tier': tier}),
    );
    if (res.statusCode != 200) {
      throw Exception(_extractApiError(res.body, 'Failed to update subscription'));
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> fetchBillingStatus() =>
      getJson('/billing/status', errorMsg: 'Failed to load billing status');

  Future<JsonObj> createStripeCheckoutSession({
    required String tier,
    required String billingCycle,
    required bool agreedToTerms,
    required bool agreedToAutoRenew,
    String tosVersion = '2026-12-03',
    String? returnUrl,
  }) async {
    final res = await http.post(
      Uri.parse('${TitleQuestApi.baseUrl}/billing/checkout-session'),
      headers: headers,
      body: jsonEncode({
        'tier': tier,
        'billing_cycle': billingCycle,
        'agreed_to_terms': agreedToTerms,
        'agreed_to_auto_renew': agreedToAutoRenew,
        'tos_version': tosVersion,
        if (returnUrl != null && returnUrl.isNotEmpty) 'return_url': returnUrl,
      }),
    );
    if (res.statusCode != 200) {
      throw Exception(_extractApiError(res.body, 'Failed to start Stripe checkout'));
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> createStripePortalSession({String? returnUrl}) async {
    final res = await http.post(
      Uri.parse('${TitleQuestApi.baseUrl}/billing/portal-session'),
      headers: headers,
      body: jsonEncode({
        if (returnUrl != null && returnUrl.isNotEmpty) 'return_url': returnUrl,
      }),
    );
    if (res.statusCode != 200) {
      throw Exception(_extractApiError(res.body, 'Failed to open Stripe billing portal'));
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> syncStripeCheckoutSession({required String sessionId}) async {
    final res = await http.post(
      Uri.parse('${TitleQuestApi.baseUrl}/billing/sync-session'),
      headers: headers,
      body: jsonEncode({'session_id': sessionId}),
    );
    if (res.statusCode != 200) {
      throw Exception(_extractApiError(res.body, 'Failed to verify Stripe checkout session'));
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> cancelAutoRenewSubscription() async {
    final res = await http.post(Uri.parse('${TitleQuestApi.baseUrl}/billing/cancel'), headers: headers);
    if (res.statusCode != 200) {
      throw Exception(_extractApiError(res.body, 'Failed to cancel subscription'));
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> resumeAutoRenewSubscription() async {
    final res = await http.post(Uri.parse('${TitleQuestApi.baseUrl}/billing/resume'), headers: headers);
    if (res.statusCode != 200) {
      throw Exception(_extractApiError(res.body, 'Failed to resume subscription'));
    }
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> syncRevenueCatSubscription() async {
    final res = await http.post(
      Uri.parse('${TitleQuestApi.baseUrl}/billing/revenuecat-sync'),
      headers: headers,
    );
    if (res.statusCode != 200) {
      throw Exception(_extractApiError(res.body, 'Failed to verify mobile subscription'));
    }
    return jsonDecode(res.body) as JsonObj;
  }
}
