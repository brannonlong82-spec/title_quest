import '../core/api_client.dart';

int maxDogsForSubscriptionTier(String tier) {
  switch (tier.toLowerCase().trim()) {
    case 'silver':
      return 4;
    case 'gold':
    case 'beta':
      return 9999;
    default:
      return 2;
  }
}

int maxGoalsPerDogForSubscriptionTier(String tier) {
  switch (tier.toLowerCase().trim()) {
    case 'silver':
      return 3;
    case 'gold':
    case 'beta':
    case 'lifetime_gold':
      return 9999;
    case 'basic':
    case 'trial':
    case 'free':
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
  final String breed;
  final String sex;
  final String activeSport;
  final String targetCode;
  final String targetName;
  String socialHandle;
  String profilePhotoUrl;
  Map<String, String> socials;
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
    required this.breed,
    required this.sex,
    required this.activeSport,
    required this.targetCode,
    required this.targetName,
    required this.socialHandle,
    this.profilePhotoUrl = '',
    Map<String, String>? socials,
    required this.earned,
    required this.requiredCount,
    this.majorsEarned = 0,
    required this.showsEntered,
    required this.judges,
  }) : socials = socials ?? {};

  factory DogProfile.fromJson(JsonObj j) {
    final rawSocials = j['socials'];
    final parsedSocials = <String, String>{};
    if (rawSocials is Map) {
      rawSocials.forEach((k, v) {
        if (v != null && v.toString().trim().isNotEmpty) {
          parsedSocials[k.toString()] = v.toString().trim();
        }
      });
    }

    return DogProfile(
      id: (j['id'] ?? '').toString(),
      callName: (j['call_name'] ?? '').toString(),
      registeredName: (j['registered_name'] ?? '').toString(),
      akcNumber: (j['akc_number'] ?? '').toString(),
      microchipNumber: (j['microchip_number'] ?? '').toString(),
      ofaUrl: (j['ofa_url'] ?? '').toString(),
      breed: (j['breed'] ?? 'All-American Dog').toString(),
      sex: (j['sex'] ?? 'F').toString(),
      activeSport: (j['active_sport'] ?? 'conformation').toString(),
      targetCode: (j['target_code'] ?? 'CH').toString(),
      targetName: (j['target_name'] ?? 'Champion').toString(),
      socialHandle: (j['social_handle'] ?? '').toString(),
      profilePhotoUrl: (j['profile_photo_url'] ?? '').toString(),
      socials: parsedSocials,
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
        'profile_photo_url': profilePhotoUrl,
        'socials': socials,
        'required_count': requiredCount,
      };
}