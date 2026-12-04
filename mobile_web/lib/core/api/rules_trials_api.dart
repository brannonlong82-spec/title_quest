import '../api_client.dart';

extension RulesTrialsApi on TitleQuestApi {
  Future<List<Map<String, dynamic>>> fetchTitles({String? sport}) =>
      getJsonList(
        '/rules/titles',
        query: sport != null && sport.isNotEmpty ? {'sport': sport} : null,
        errorMsg: 'Failed to load titles',
      );

  Future<Map<String, dynamic>> fetchRoadmap(String targetCode) =>
      getJson('/rules/roadmap/$targetCode', errorMsg: 'Failed to load roadmap');

  Future<Map<String, dynamic>> calculatePoints({
    required String division,
    required String breed,
    required String sex,
    required int dogsDefeated,
  }) =>
      getJson(
        '/rules/points',
        query: {
          'division': division,
          'breed': breed,
          'sex': sex,
          'defeated': dogsDefeated.toString(),
        },
        errorMsg: 'Failed to calculate points',
      );

  Future<List<Map<String, dynamic>>> discoverTrials({String? sport}) =>
      getJsonList(
        '/trials/discover',
        query: sport != null && sport.isNotEmpty ? {'sport': sport} : null,
        errorMsg: 'Failed to load upcoming trials',
      );

  Future<JsonObj> aiDiscoverTrials({
    required String originLocation,
    double? userLat,
    double? userLng,
    required String state,
    required int maxMiles,
    required String scope,
    String? sport,
    required List<JsonObj> dogs,
  }) =>
      postJson(
        '/trials/ai-discover',
        {
          'origin_location': originLocation,
          'user_lat': ?userLat,
          'user_lng': ?userLng,
          'state': state,
          'max_miles': maxMiles,
          'scope': scope,
          if (sport != null && sport.isNotEmpty) 'sport': sport,
          'dogs': dogs,
        },
        errorMsg: 'Failed to run AI event discovery',
      );

  Future<Map<String, dynamic>> fetchShowSchedule() =>
      getJson('/trials/schedule', errorMsg: 'Failed to load show schedule');

  Future<Map<String, dynamic>> saveScheduledRun(Map<String, dynamic> run) =>
      postJson('/trials/schedule', run, errorMsg: 'Failed to save scheduled run');
}