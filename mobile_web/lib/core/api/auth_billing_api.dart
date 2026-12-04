import 'dart:convert';
import 'package:http/http.dart' as http;
import '../api_client.dart';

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

  Future<JsonObj> updateSubscriptionTier(String tier) =>
      postJson(
        '/auth/tier',
        {'tier': tier},
        errorMsg: 'Failed to update subscription',
        useBodyError: true,
      );

  Future<JsonObj> fetchBillingStatus() =>
      getJson('/billing/status', errorMsg: 'Failed to load billing status');

  Future<JsonObj> startAutoRenewTrial({
    required String tier,
    required String billingCycle,
    required String cardLast4,
    String cardBrand = 'Visa',
    required bool agreedToTerms,
    required bool agreedToAutoRenew,
    String tosVersion = '2026-12-03',
  }) =>
      postJson(
        '/billing/start-trial',
        {
          'tier': tier,
          'billing_cycle': billingCycle,
          'card_last4': cardLast4,
          'card_brand': cardBrand,
          'agreed_to_terms': agreedToTerms,
          'agreed_to_auto_renew': agreedToAutoRenew,
          'tos_version': tosVersion,
        },
        errorMsg: 'Failed to start trial subscription',
        useBodyError: true,
      );

  Future<JsonObj> cancelAutoRenewSubscription() async {
    final res = await http.post(Uri.parse('${TitleQuestApi.baseUrl}/billing/cancel'), headers: headers);
    if (res.statusCode != 200) throw Exception('Failed to cancel subscription');
    return jsonDecode(res.body) as JsonObj;
  }

  Future<JsonObj> resumeAutoRenewSubscription() async {
    final res = await http.post(Uri.parse('${TitleQuestApi.baseUrl}/billing/resume'), headers: headers);
    if (res.statusCode != 200) throw Exception('Failed to resume subscription');
    return jsonDecode(res.body) as JsonObj;
  }
}