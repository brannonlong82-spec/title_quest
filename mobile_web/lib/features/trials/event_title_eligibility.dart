import '../../core/api_client.dart';

enum TitleEligibilityStatus {
  eligibleNow,
  unlocksPrerequisite,
  earned,
}

class EventTitleOption {
  final String code;
  final String name;
  final String sport;
  final String category;
  final String dogCallName;
  final int dogIndex;
  final TitleEligibilityStatus status;
  final String reason;
  final int remainingLegs;
  final int remainingPoints;
  final int remainingMajors;

  const EventTitleOption({
    required this.code,
    required this.name,
    required this.sport,
    required this.category,
    required this.dogCallName,
    required this.dogIndex,
    required this.status,
    required this.reason,
    this.remainingLegs = 0,
    this.remainingPoints = 0,
    this.remainingMajors = 0,
  });

  bool get isSelectable => status != TitleEligibilityStatus.earned;
}

class EventTitleEligibility {
  static const List<Map<String, dynamic>> _fallbackCatalog = [
    // Scent Work — Overall Level Titles
    {
      'sport': 'scent_work',
      'code': 'SWN',
      'name': 'Scent Work Novice',
      'category': 'overall_level',
      'required_element_titles': ['SCN', 'SIN', 'SEN', 'SBN'],
      'prerequisite_code': null,
      'reason': 'Requires Novice element titles in Container, Interior, Exterior, and Buried.',
    },
    {
      'sport': 'scent_work',
      'code': 'SWA',
      'name': 'Scent Work Advanced',
      'category': 'overall_level',
      'required_element_titles': ['SCA', 'SIA', 'SEA', 'SBA'],
      'prerequisite_code': 'SWN',
      'reason': 'Requires SWN plus Advanced element titles (SCA, SIA, SEA, SBA).',
    },
    {
      'sport': 'scent_work',
      'code': 'SWE',
      'name': 'Scent Work Excellent',
      'category': 'overall_level',
      'required_element_titles': ['SCE', 'SIE', 'SEE', 'SBE'],
      'prerequisite_code': 'SWA',
      'reason': 'Requires SWA plus Excellent element titles (SCE, SIE, SEE, SBE).',
    },
    {
      'sport': 'scent_work',
      'code': 'SWM',
      'name': 'Scent Work Master',
      'category': 'overall_level',
      'required_element_titles': ['SCM', 'SIM', 'SEM', 'SBM'],
      'prerequisite_code': 'SWE',
      'reason': 'Requires SWE plus Master element titles (SCM, SIM, SEM, SBM).',
    },
    {
      'sport': 'scent_work',
      'code': 'SWD',
      'name': 'Scent Work Detective',
      'category': 'detective',
      'required_legs': 10,
      'prerequisite_code': null,
      'reason': 'Requires at least one Master element title (SCM/SIM/SEM/SBM) and 10 Detective Qs.',
    },
    // Scent Work — Element Chains
    {'sport': 'scent_work', 'code': 'SCN', 'name': 'Container Novice', 'category': 'element', 'required_legs': 3, 'prerequisite_code': null, 'reason': '3 qualifying runs in Container Novice under 2+ judges.'},
    {'sport': 'scent_work', 'code': 'SCA', 'name': 'Container Advanced', 'category': 'element', 'required_legs': 3, 'prerequisite_code': 'SCN', 'reason': '3 qualifying runs in Container Advanced under 2+ judges.'},
    {'sport': 'scent_work', 'code': 'SCE', 'name': 'Container Excellent', 'category': 'element', 'required_legs': 3, 'prerequisite_code': 'SCA', 'reason': '3 qualifying runs in Container Excellent under 2+ judges.'},
    {'sport': 'scent_work', 'code': 'SCM', 'name': 'Container Master', 'category': 'element', 'required_legs': 3, 'prerequisite_code': 'SCE', 'reason': '3 qualifying runs in Container Master under 2+ judges.'},
    {'sport': 'scent_work', 'code': 'SIN', 'name': 'Interior Novice', 'category': 'element', 'required_legs': 3, 'prerequisite_code': null, 'reason': '3 qualifying runs in Interior Novice under 2+ judges.'},
    {'sport': 'scent_work', 'code': 'SIA', 'name': 'Interior Advanced', 'category': 'element', 'required_legs': 3, 'prerequisite_code': 'SIN', 'reason': '3 qualifying runs in Interior Advanced under 2+ judges.'},
    {'sport': 'scent_work', 'code': 'SIE', 'name': 'Interior Excellent', 'category': 'element', 'required_legs': 3, 'prerequisite_code': 'SIA', 'reason': '3 qualifying runs in Interior Excellent under 2+ judges.'},
    {'sport': 'scent_work', 'code': 'SIM', 'name': 'Interior Master', 'category': 'element', 'required_legs': 3, 'prerequisite_code': 'SIE', 'reason': '3 qualifying runs in Interior Master under 2+ judges.'},
    {'sport': 'scent_work', 'code': 'SEN', 'name': 'Exterior Novice', 'category': 'element', 'required_legs': 3, 'prerequisite_code': null, 'reason': '3 qualifying runs in Exterior Novice under 2+ judges.'},
    {'sport': 'scent_work', 'code': 'SEA', 'name': 'Exterior Advanced', 'category': 'element', 'required_legs': 3, 'prerequisite_code': 'SEN', 'reason': '3 qualifying runs in Exterior Advanced under 2+ judges.'},
    {'sport': 'scent_work', 'code': 'SEE', 'name': 'Exterior Excellent', 'category': 'element', 'required_legs': 3, 'prerequisite_code': 'SEA', 'reason': '3 qualifying runs in Exterior Excellent under 2+ judges.'},
    {'sport': 'scent_work', 'code': 'SEM', 'name': 'Exterior Master', 'category': 'element', 'required_legs': 3, 'prerequisite_code': 'SEE', 'reason': '3 qualifying runs in Exterior Master under 2+ judges.'},
    {'sport': 'scent_work', 'code': 'SBN', 'name': 'Buried Novice', 'category': 'element', 'required_legs': 3, 'prerequisite_code': null, 'reason': '3 qualifying runs in Buried Novice under 2+ judges.'},
    {'sport': 'scent_work', 'code': 'SBA', 'name': 'Buried Advanced', 'category': 'element', 'required_legs': 3, 'prerequisite_code': 'SBN', 'reason': '3 qualifying runs in Buried Advanced under 2+ judges.'},
    {'sport': 'scent_work', 'code': 'SBE', 'name': 'Buried Excellent', 'category': 'element', 'required_legs': 3, 'prerequisite_code': 'SBA', 'reason': '3 qualifying runs in Buried Excellent under 2+ judges.'},
    {'sport': 'scent_work', 'code': 'SBM', 'name': 'Buried Master', 'category': 'element', 'required_legs': 3, 'prerequisite_code': 'SBE', 'reason': '3 qualifying runs in Buried Master under 2+ judges.'},
    // Conformation & Performance Core
    {'sport': 'conformation', 'code': 'CH', 'name': 'Champion', 'category': 'title', 'required_legs': 15, 'prerequisite_code': null, 'reason': '15 championship points including two majors under different judges.'},
    {'sport': 'conformation', 'code': 'GCH', 'name': 'Grand Champion', 'category': 'title', 'required_legs': 25, 'prerequisite_code': 'CH', 'reason': 'Requires CH plus 25 GCH points including majors.'},
    {'sport': 'agility', 'code': 'NA', 'name': 'Novice Agility', 'category': 'title', 'required_legs': 3, 'prerequisite_code': null, 'reason': '3 qualifying runs in Novice Standard Agility.'},
    {'sport': 'agility', 'code': 'OA', 'name': 'Open Agility', 'category': 'title', 'required_legs': 3, 'prerequisite_code': 'NA', 'reason': 'Requires NA plus 3 qualifying runs in Open Standard Agility.'},
    {'sport': 'agility', 'code': 'AX', 'name': 'Agility Excellent', 'category': 'title', 'required_legs': 3, 'prerequisite_code': 'OA', 'reason': 'Requires OA plus 3 qualifying runs in Excellent Standard Agility.'},
    {'sport': 'agility', 'code': 'MX', 'name': 'Master Agility', 'category': 'title', 'required_legs': 10, 'prerequisite_code': 'AX', 'reason': 'Requires AX plus 10 qualifying runs in Master Standard Agility.'},
    {'sport': 'agility', 'code': 'MACH', 'name': 'Master Agility Champion', 'category': 'championship', 'required_legs': 20, 'prerequisite_code': 'MX', 'reason': 'Requires 20 Double Qs and 750 speed points.'},
    {'sport': 'rally', 'code': 'RN', 'name': 'Rally Novice', 'category': 'title', 'required_legs': 3, 'prerequisite_code': null, 'reason': '3 qualifying scores of 70+ in Rally Novice.'},
    {'sport': 'rally', 'code': 'RI', 'name': 'Rally Intermediate', 'category': 'title', 'required_legs': 3, 'prerequisite_code': 'RN', 'reason': 'Requires RN plus 3 qualifying scores of 70+ in Rally Intermediate.'},
    {'sport': 'rally', 'code': 'RA', 'name': 'Rally Advanced', 'category': 'title', 'required_legs': 3, 'prerequisite_code': 'RI', 'reason': 'Requires RI plus 3 qualifying scores of 70+ in Rally Advanced.'},
    {'sport': 'rally', 'code': 'RE', 'name': 'Rally Excellent', 'category': 'title', 'required_legs': 3, 'prerequisite_code': 'RA', 'reason': 'Requires RA plus 3 qualifying scores of 70+ in Rally Excellent.'},
    {'sport': 'rally', 'code': 'RM', 'name': 'Rally Master', 'category': 'title', 'required_legs': 10, 'prerequisite_code': 'RE', 'reason': 'Requires RE plus 10 qualifying scores of 85+ in Rally Master.'},
    {'sport': 'obedience', 'code': 'CD', 'name': 'Companion Dog', 'category': 'title', 'required_legs': 3, 'prerequisite_code': null, 'reason': '3 qualifying scores of 170+ in Novice Obedience.'},
    {'sport': 'obedience', 'code': 'CDX', 'name': 'Companion Dog Excellent', 'category': 'title', 'required_legs': 3, 'prerequisite_code': 'CD', 'reason': 'Requires CD plus 3 qualifying scores in Open Obedience.'},
    {'sport': 'obedience', 'code': 'UD', 'name': 'Utility Dog', 'category': 'title', 'required_legs': 3, 'prerequisite_code': 'CDX', 'reason': 'Requires CDX plus 3 qualifying scores in Utility Obedience.'},
  ];

  static String normalizeSport(String raw) {
    final s = raw.toLowerCase().trim().replaceAll(RegExp(r'[\s-]+'), '_');
    if (s.contains('scent')) return 'scent_work';
    if (s.contains('agil')) return 'agility';
    if (s.contains('rally')) return 'rally';
    if (s.contains('obed')) return 'obedience';
    if (s.contains('conf') || s.contains('show')) return 'conformation';
    if (s.contains('fast_cat') || s.contains('coursing')) return 'fast_cat';
    return s;
  }

  static bool isUpcomingOrActiveTrial(JsonObj event) {
    final rawStatus = (event['status'] ?? '').toString().toLowerCase().trim();
    if (rawStatus == 'completed' || rawStatus == 'past') {
      final hasResults = event['has_results'] == true;
      if (hasResults) return false;
    }

    final rawDate = (event['end_date'] ?? event['event_date'] ?? '').toString().trim();
    if (rawDate.isNotEmpty) {
      final parsed = DateTime.tryParse(rawDate);
      if (parsed != null) {
        final now = DateTime.now();
        final todayStart = DateTime(now.year, now.month, now.day);
        final eventDay = DateTime(parsed.year, parsed.month, parsed.day);
        // Keep events from today onward in Upcoming/Active; never mark future trials completed.
        return !eventDay.isBefore(todayStart);
      }
    }
    return true;
  }

  static Set<String> _extractEarnedCodes(dynamic dog) {
    final codes = <String>{};
    final target = (dog.targetCode ?? '').toString().toUpperCase().trim();
    if ((dog.earned as int? ?? 0) >= (dog.requiredCount as int? ?? 1) && target.isNotEmpty) {
      codes.add(target);
    }
    try {
      final dynamic earnedList = (dog as dynamic).earnedTitles;
      if (earnedList is Iterable) {
        for (final item in earnedList) {
          final c = item.toString().toUpperCase().trim();
          if (c.isNotEmpty) codes.add(c);
        }
      }
    } catch (_) {}
    return codes;
  }

  static List<EventTitleOption> computeAvailableTitles({
    required JsonObj event,
    required List<dynamic> dogs,
    List<JsonObj> rulesCatalog = const [],
    int? focusDogIndex,
    bool includeEarned = false,
  }) {
    final catalog = rulesCatalog.isNotEmpty ? rulesCatalog : _fallbackCatalog;
    final offeredSports = (event['sports_offered'] as List<dynamic>? ?? [])
        .map((s) => normalizeSport(s.toString()))
        .where((s) => s.isNotEmpty)
        .toSet();

    final offeredClasses = (event['classes_offered'] as List<dynamic>? ?? [])
        .map((c) => c.toString().toUpperCase().trim())
        .where((c) => c.isNotEmpty)
        .toSet();

    final targetDogs = (focusDogIndex != null && focusDogIndex >= 0 && focusDogIndex < dogs.length)
        ? [MapEntry(focusDogIndex, dogs[focusDogIndex])]
        : List.generate(dogs.length, (i) => MapEntry(i, dogs[i]));

    final results = <EventTitleOption>[];

    for (final entry in targetDogs) {
      final idx = entry.key;
      final dog = entry.value;
      final dogSport = normalizeSport((dog.activeSport ?? '').toString());
      final dogName = (dog.callName ?? 'Dog').toString();
      final targetCode = (dog.targetCode ?? '').toString().toUpperCase().trim();
      final earnedCodes = _extractEarnedCodes(dog);

      for (final rule in catalog) {
        final ruleSport = normalizeSport((rule['sport'] ?? '').toString());
        final code = (rule['code'] ?? '').toString().toUpperCase().trim();
        if (code.isEmpty || ruleSport.isEmpty) continue;

        // Event-first filter: title must belong to a sport offered by this event,
        // or match the dog's active sport when the event lists that sport.
        if (offeredSports.isNotEmpty) {
          if (!offeredSports.contains(ruleSport)) continue;
        } else if (dogSport.isNotEmpty && ruleSport != dogSport) {
          continue;
        }

        // If the event explicitly lists offered classes/codes, filter to matching codes/elements
        if (offeredClasses.isNotEmpty) {
          final reqElems = (rule['required_element_titles'] as List<dynamic>? ?? [])
              .map((e) => e.toString().toUpperCase().trim())
              .toSet();
          final classMatches = offeredClasses.contains(code) ||
              offeredClasses.any((cl) => code.contains(cl) || cl.contains(code)) ||
              reqElems.any((el) => offeredClasses.contains(el));
          if (!classMatches) continue;
        }

        final isEarned = earnedCodes.contains(code);
        if (isEarned && !includeEarned) continue;

        final prereq = (rule['prerequisite_code'] ?? '').toString().toUpperCase().trim();
        final hasPrereq = prereq.isEmpty || earnedCodes.contains(prereq);

        final isCurrentGoal = code == targetCode;
        final earnedLegs = isCurrentGoal ? (dog.earned as int? ?? 0) : 0;
        final reqLegs = (rule['required_legs'] as int? ?? 3);
        final remainingLegs = (reqLegs - earnedLegs).clamp(0, reqLegs);

        final status = isEarned
            ? TitleEligibilityStatus.earned
            : (hasPrereq ? TitleEligibilityStatus.eligibleNow : TitleEligibilityStatus.unlocksPrerequisite);

        final reasonText = isEarned
            ? 'Already earned on $dogName\'s record.'
            : (hasPrereq
                ? (rule['reason'] ?? 'Eligible to compete for $code at this event.').toString()
                : 'Complete $prereq first to unlock $code.');

        results.add(
          EventTitleOption(
            code: code,
            name: (rule['name'] ?? code).toString(),
            sport: ruleSport,
            category: (rule['category'] ?? 'title').toString(),
            dogCallName: dogName,
            dogIndex: idx,
            status: status,
            reason: reasonText,
            remainingLegs: remainingLegs,
          ),
        );
      }
    }

    // Prioritize eligible titles and the dog's active target code first
    results.sort((a, b) {
      int rank(TitleEligibilityStatus s) {
        switch (s) {
          case TitleEligibilityStatus.eligibleNow:
            return 0;
          case TitleEligibilityStatus.unlocksPrerequisite:
            return 1;
          case TitleEligibilityStatus.earned:
            return 2;
        }
      }
      final rCmp = rank(a.status).compareTo(rank(b.status));
      if (rCmp != 0) return rCmp;
      return a.code.compareTo(b.code);
    });

    return results;
  }
}