import '../api_client.dart';

extension TrialsApi on TitleQuestApi {
  Future<List<JsonObj>> discoverTrials({String? sport}) {
    final query = (sport != null && sport.isNotEmpty) ? {'sport': sport} : null;
    return getJsonList('/trials/discover', query: query);
  }

  Future<JsonObj> fetchShowSchedule() => getJson('/trials/schedule');

  Future<JsonObj> saveScheduledRun(JsonObj run) =>
      postJson('/trials/schedule', run);
}