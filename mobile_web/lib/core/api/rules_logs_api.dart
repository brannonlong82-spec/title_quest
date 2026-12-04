import '../api_client.dart';

extension RulesLogsApi on TitleQuestApi {
  Future<List<JsonObj>> fetchTitles({String? sport}) {
    final query = (sport != null && sport.isNotEmpty) ? {'sport': sport} : null;
    return getJsonList('/rules/titles', query: query);
  }

  Future<JsonObj> fetchRoadmap(String targetCode) =>
      getJson('/rules/roadmap/$targetCode');

  Future<JsonObj> calculatePoints({
    required String division,
    required String breed,
    required String sex,
    required int dogsDefeated,
  }) {
    return getJson('/rules/points', query: {
      'division': division,
      'breed': breed,
      'sex': sex,
      'defeated': dogsDefeated.toString(),
    });
  }

  Future<JsonObj> submitRingsideLog({
    required String dogId,
    required String eventName,
    required String sport,
    required String className,
    required String outcome,
    required int dogsDefeated,
    required String judgeName,
    double score = 0,
    String notes = '',
  }) {
    return postJson('/logs', {
      'dog_id': dogId,
      'event_name': eventName,
      'sport': sport,
      'class_name': className,
      'outcome': outcome,
      'score': score,
      'dogs_defeated': dogsDefeated,
      'judge_name': judgeName,
      'notes': notes,
    });
  }

  Future<JsonObj> fetchProgress() => getJson('/progress');
}