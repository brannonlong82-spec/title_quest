import '../api_client.dart';

extension SocialKennelApi on TitleQuestApi {
  Future<JsonObj> fetchSocialLinks({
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

  Future<JsonObj> saveSocialLinks({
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

  Future<JsonObj> fetchCanvaStatus({String userKey = 'default'}) =>
      getJson(
        '/social/canva/status',
        query: {'user_key': userKey},
        errorMsg: 'Failed to check Canva status',
      );

  Future<JsonObj> fetchCanvaAuthUrl({String userKey = 'default'}) =>
      getJson(
        '/social/canva/auth-url',
        query: {'user_key': userKey},
        errorMsg: 'Failed to get Canva authorization URL',
      );

  Future<JsonObj> createCanvaSocialPost({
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

  // Kennel Profile
  Future<JsonObj> updateKennelProfile({
    required String fullName,
    required String kennelName,
    required String akcDivision,
  }) =>
      putJson(
        '/kennel/profile',
        {
          'full_name': fullName,
          'kennel_name': kennelName,
          'akc_division': akcDivision,
        },
        errorMsg: 'Failed to update kennel profile',
      );

  // Breeder Litters & Puppy Buyers
  Future<List<JsonObj>> fetchLitters() =>
      getJsonList('/litters', errorMsg: 'Failed to load litters');

  Future<JsonObj> createLitter(JsonObj payload) =>
      postJson('/litters', payload, allowCreated: true, errorMsg: 'Failed to create litter');

  Future<void> deleteLitter(String litterId) =>
      deleteReq('/litters/litterId', errorMsg: 'Failed to delete litter');

  Future<JsonObj> addPuppyBuyer(String litterId, JsonObj payload) =>
      postJson(
        '/litters/litterId/puppies',
        payload,
        allowCreated: true,
        errorMsg: 'Failed to add puppy buyer',
      );

  Future<void> deletePuppyBuyer(String litterId, String puppyId) =>
      deleteReq('/litters/litterId/puppies/puppyId', errorMsg: 'Failed to remove puppy buyer');

  Future<JsonObj> composeLitterGreeting({
    required String litterId,
    required String greetingType,
    required String kennelName,
    String customNote = '',
  }) =>
      postJson(
        '/litters/litterId/compose-greeting',
        {
          'greeting_type': greetingType,
          'kennel_name': kennelName,
          'custom_note': customNote,
        },
        errorMsg: 'Failed to generate greeting card',
      );

  // Co-Owners & Handlers
  Future<List<JsonObj>> fetchKennelTeam() =>
      getJsonList('/kennel/team', errorMsg: 'Failed to load co-owners & handlers');

  Future<JsonObj> addKennelTeamMember(JsonObj payload) =>
      postJson('/kennel/team', payload, allowCreated: true, errorMsg: 'Failed to invite team member');

  Future<void> deleteKennelTeamMember(String memberId) =>
      deleteReq('/kennel/team/memberId', errorMsg: 'Failed to remove team member');

  // Season Show & Travel Expenses
  Future<List<JsonObj>> fetchKennelExpenses() =>
      getJsonList('/kennel/expenses', errorMsg: 'Failed to load expenses');

  Future<JsonObj> addKennelExpense(JsonObj payload) =>
      postJson('/kennel/expenses', payload, allowCreated: true, errorMsg: 'Failed to log expense');

  Future<void> deleteKennelExpense(String expenseId) =>
      deleteReq('/kennel/expenses/expenseId', errorMsg: 'Failed to delete expense');
}