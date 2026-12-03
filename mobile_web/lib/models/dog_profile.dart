import '../core/api_client.dart';

int maxDogsForSubscriptionTier(String tier) {
  switch (tier.toLowerCase().trim()) {
    case 'silver':
      return 3;
    case 'beta':
    case 'gold':
      return 9999;
    default:
      return 1;
  }
}

class DogProfile {
  final String id;
  final String callName;
  final String registeredName;
  final String akcNumber;
  final String microchipNumber;
  final String ofaUrl;
  final String sourceSystem;
  final String sourceReference;
  final DateTime? importedAt;
  final String breed;
  final String sex;
  final String activeSport;
  final String targetCode;
  final String targetName;
  final String socialHandle;
  int earned;
  int requiredCount;
  int majorsEarned;
  int showsEntered;
  List<String> judges;

  DogProfile({
    required this.id,
    required this.callName,
    required this.registeredName,
    this.akcNumber = '',
    this.microchipNumber = '',
    this.ofaUrl = '',
    this.sourceSystem = 'manual',
    this.sourceReference = '',
    this.importedAt,
    required this.breed,
    required this.sex,
    required this.activeSport,
    required this.targetCode,
    required this.targetName,
    required this.socialHandle,
    required this.earned,
    required this.requiredCount,
    this.majorsEarned = 0,
    required this.showsEntered,
    required this.judges,
  });

  factory DogProfile.fromJson(JsonObj j) {
    return DogProfile(
      id: (j['id'] ?? '').toString(),
      callName: (j['call_name'] ?? '').toString(),
      registeredName: (j['registered_name'] ?? '').toString(),
      akcNumber: (j['akc_number'] ?? '').toString(),
      microchipNumber: (j['microchip_number'] ?? '').toString(),
      ofaUrl: (j['ofa_url'] ?? '').toString(),
      sourceSystem: (j['source_system'] ?? 'manual').toString(),
      sourceReference: (j['source_reference'] ?? '').toString(),
      importedAt: j['imported_at'] != null ? DateTime.tryParse(j['imported_at'].toString()) : null,
      breed: (j['breed'] ?? 'All-American Dog').toString(),
      sex: (j['sex'] ?? 'F').toString(),
      activeSport: (j['active_sport'] ?? 'conformation').toString(),
      targetCode: (j['target_code'] ?? 'CH').toString(),
      targetName: (j['target_name'] ?? 'Champion').toString(),
      socialHandle: (j['social_handle'] ?? '').toString(),
      earned: (j['earned'] as num?)?.toInt() ?? 0,
      requiredCount: (j['required_count'] as num?)?.toInt() ?? 15,
      majorsEarned: (j['majors_earned'] as num?)?.toInt() ?? 0,
      showsEntered: (j['shows_entered'] as num?)?.toInt() ?? 0,
      judges: ((j['judges'] as List<dynamic>?) ?? []).map((e) => e.toString()).toList(),
    );
  }

  JsonObj toJson() => {
        'id': id,
        'call_name': callName,
        'registered_name': registeredName,
        'akc_number': akcNumber,
        'microchip_number': microchipNumber,
        'ofa_url': ofaUrl,
        'breed': breed,
        'sex': sex,
        'active_sport': activeSport,
        'target_code': targetCode,
        'target_name': targetName,
        'social_handle': socialHandle,
        'required_count': requiredCount,
      };
}