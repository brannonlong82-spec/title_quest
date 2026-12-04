import '../api_client.dart';

extension KennelCrmApi on TitleQuestApi {
  Future<List<JsonObj>> fetchLitters() => getJsonList('/litters');

  Future<JsonObj> createLitter(JsonObj payload) =>
      postJson('/litters', payload);

  Future<JsonObj> addPuppyBuyer(String litterId, JsonObj payload) =>
      postJson('/litters/$litterId/puppies', payload);

  Future<JsonObj> composeLitterGreeting({
    required String litterId,
    required String greetingType,
    required String kennelName,
    String customNote = '',
  }) {
    return postJson('/litters/$litterId/compose-greeting', {
      'greeting_type': greetingType,
      'kennel_name': kennelName,
      'custom_note': customNote,
    });
  }
}