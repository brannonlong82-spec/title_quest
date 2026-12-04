import '../api_client.dart';

extension HealthHeatApi on TitleQuestApi {
  Future<List<JsonObj>> fetchHealthRecords({String? dogId}) =>
      getJsonList(
        '/health-records',
        query: dogId != null && dogId.isNotEmpty ? {'dog_id': dogId} : null,
        errorMsg: 'Failed to load health records',
      );

  Future<JsonObj> createHealthRecord(JsonObj payload) =>
      postJson(
        '/health-records',
        payload,
        allowCreated: true,
        errorMsg: 'Failed to save health record',
        useBodyError: true,
      );

  Future<void> deleteHealthRecord(String id) =>
      deleteReq('/health-records/$id', errorMsg: 'Failed to delete health record');

  Future<List<JsonObj>> fetchHeatCycles(String dogId) =>
      getJsonList(
        '/heat-cycles',
        query: {'dog_id': dogId},
        errorMsg: 'Failed to load heat cycles',
      );

  Future<JsonObj> createHeatCycle(JsonObj payload) =>
      postJson(
        '/heat-cycles',
        payload,
        allowCreated: true,
        errorMsg: 'Failed to log heat cycle',
      );

  Future<JsonObj> addProgesteroneLog(String cycleId, JsonObj payload) =>
      postJson(
        '/heat-cycles/$cycleId/progesterone',
        payload,
        errorMsg: 'Failed to save progesterone test',
      );
}