import '../api_client.dart';

extension AuthApi on TitleQuestApi {
  Future<JsonObj> register({
    required String fullName,
    required String email,
    required String password,
    String kennelName = '',
    String akcDivision = 'Division 4 (Midwest)',
  }) async {
    final data = await postJson('/auth/register', {
      'full_name': fullName,
      'email': email,
      'password': password,
      'kennel_name': kennelName,
      'akc_division': akcDivision,
    });
    authToken = data['token'] as String?;
    return data;
  }

  Future<JsonObj> login({
    required String email,
    required String password,
  }) async {
    final data = await postJson('/auth/login', {
      'email': email,
      'password': password,
    });
    authToken = data['token'] as String?;
    return data;
  }

  Future<JsonObj> fetchCurrentUser() => getJson('/auth/me');
}