import '../api_client.dart';

extension SocialKennelApi on TitleQuestApi {
  Future<Map<String, dynamic>> fetchSocialLinks({
    required String scope,
    required String targetId,
  }) =>
      getJson(
        '/social/links',
        query: {
          'scope': scope,
          'id': targetId,
        },
        errorMsg: 'Failed to load social links',
      );

  Future<Map<String, dynamic>> saveSocialLinks({
    required String scope,
    required String targetId,
    required bool fallbackToKennelSocial,
    required Map<String, String> links,
  }) =>
      putJson(
        '/social/links',
        {
          'scope': scope,
          'target_id': targetId,
          'fallback_to_kennel_social': fallbackToKennelSocial,
          'links': links,
        },
        errorMsg: 'Failed to save social links',
      );

  Future<Map<String, dynamic>> fetchCanvaStatus({String userKey = 'default'}) =>
      getJson(
        '/social/canva/status',
        query: {'user_key': userKey},
        errorMsg: 'Failed to check Canva status',
      );

  Future<Map<String, dynamic>> fetchCanvaAuthUrl({String userKey = 'default'}) =>
      getJson(
        '/social/canva/auth-url',
        query: {'user_key': userKey},
        errorMsg: 'Failed to get Canva authorization URL',
      );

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
  }) =>
      postJson(
        '/social/canva/create-post',
        {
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
        },
        errorMsg: 'Failed to prepare Canva post',
      );

  Future<List<JsonObj>> fetchLitters() =>
      getJsonList('/litters', errorMsg: 'Failed to load litters');

  Future<JsonObj> createLitter(JsonObj payload) =>
      postJson('/litters', payload, allowCreated: true, errorMsg: 'Failed to create litter');

  Future<JsonObj> addPuppyBuyer(String litterId, JsonObj payload) =>
      postJson(
        '/litters/$litterId/puppies',
        payload,
        allowCreated: true,
        errorMsg: 'Failed to add puppy buyer',
      );

  Future<JsonObj> composeLitterGreeting({
    required String litterId,
    required String greetingType,
    required String kennelName,
    String customNote = '',
  }) =>
      postJson(
        '/litters/$litterId/compose-greeting',
        {
          'greeting_type': greetingType,
          'kennel_name': kennelName,
          'custom_note': customNote,
        },
        errorMsg: 'Failed to generate greeting card',
      );
}