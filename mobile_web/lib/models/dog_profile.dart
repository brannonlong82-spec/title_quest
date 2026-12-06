import '../core/api_client.dart';

int maxDogsForSubscriptionTier(String tier) {
  switch (tier.toLowerCase().trim()) {
    case 'basic':
    case 'trial':
    case 'free':
      return 1;
    case 'silver':
      return 3;
    case 'gold':
    case 'beta':
    case 'lifetime_gold':
      return 9999;
    default:
      return 1;
  }
}

int monthlyFileImportLimitForTier(String tier) {
  switch (tier.toLowerCase().trim()) {
    case 'basic':
    case 'trial':
    case 'free':
      return 25;
    case 'silver':
      return 75;
    case 'beta':
      return 250;
    case 'gold':
    case 'lifetime_gold':
      return 9999;
    default:
      return 25;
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
  final String dateOfBirth;
  final bool dobEstimated;
  final String sex;
  final String jumpHeight;
  final String activeSport;
  final String targetCode;
  final String targetName;
  String socialHandle;
  String profilePhotoUrl;
  Map<String, String> socials;
  List<JsonObj> goals;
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
    this.dateOfBirth = '',
    this.dobEstimated = false,
    required this.sex,
    this.jumpHeight = '20"',
    required this.activeSport,
    required this.targetCode,
    required this.targetName,
    required this.socialHandle,
    this.profilePhotoUrl = '',
    Map<String, String>? socials,
    List<JsonObj>? goals,
    required this.earned,
    required this.requiredCount,
    this.majorsEarned = 0,
    required this.showsEntered,
    required this.judges,
  })  : socials = socials ?? {},
        goals = goals ?? [];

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

    final rawGoals = j['goals'];
    final parsedGoals = <JsonObj>[];
    if (rawGoals is List) {
      for (final g in rawGoals) {
        if (g is Map) {
          parsedGoals.add(g.map((k, v) => MapEntry(k.toString(), v)));
        }
      }
    }

    final String activeSp = (j['active_sport'] ?? 'conformation').toString();
    final String tCode = (j['target_code'] ?? 'CH').toString();
    final String tName = (j['target_name'] ?? 'Champion').toString();
    final int reqCnt = (j['required_count'] as num?)?.toInt() ?? (activeSp == 'conformation' ? 15 : 3);

    if (parsedGoals.isEmpty) {
      parsedGoals.add(<String, dynamic>{
        'sport': activeSp,
        'target_code': tCode,
        'target_name': tName,
        'required_count': reqCnt,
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
      dateOfBirth: (j['date_of_birth'] ?? j['dateOfBirth'] ?? '').toString(),
      dobEstimated: j['dob_estimated'] == true || j['dobEstimated'] == true,
      sex: (j['sex'] ?? 'F').toString(),
      jumpHeight: (j['jump_height'] ?? '').toString().isNotEmpty ? j['jump_height'].toString() : '20"',
      activeSport: activeSp,
      targetCode: tCode,
      targetName: tName,
      socialHandle: (j['social_handle'] ?? '').toString(),
      profilePhotoUrl: (j['profile_photo_url'] ?? '').toString(),
      socials: parsedSocials,
      goals: parsedGoals,
      earned: (j['earned'] as num?)?.toInt() ?? 0,
      requiredCount: reqCnt,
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
        'date_of_birth': dateOfBirth,
        'dob_estimated': dobEstimated,
        'sex': sex,
        'jump_height': jumpHeight,
        'active_sport': activeSport,
        'target_code': targetCode,
        'target_name': targetName,
        'social_handle': socialHandle,
        'profile_photo_url': profilePhotoUrl,
        'socials': socials,
        'goals': goals,
        'required_count': requiredCount,
      };
}