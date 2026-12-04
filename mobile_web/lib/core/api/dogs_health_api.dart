import '../api_client.dart';

extension DogsHealthApi on TitleQuestApi {
  Future<List<JsonObj>> fetchDogGoals(String dogId) async {
    final decoded = await getJson('/dogs/$dogId/goals');
    return ((decoded['goals'] as List<dynamic>?) ?? []).cast<JsonObj>();
  }

  Future<JsonObj> addDogGoal(String dogId, JsonObj payload) =>
      postJson('/dogs/$dogId/goals', payload);

  Future<void> deleteDogGoal(String dogId, String goalId) =>
      deleteReq('/dogs/$dogId/goals/$goalId');

  Future<List<JsonObj>> fetchHealthRecords({String? dogId}) {
    final query = (dogId != null && dogId.isNotEmpty) ? {'dog_id': dogId} : null;
    return getJsonList('/health-records', query: query);
  }

  Future<JsonObj> createHealthRecord(JsonObj payload) =>
      postJson('/health-records', payload);

  Future<void> deleteHealthRecord(String id) =>
      deleteReq('/health-records/$id');
}