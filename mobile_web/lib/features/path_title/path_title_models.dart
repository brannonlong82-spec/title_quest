import '../../core/api_client.dart';

class ShowHistoryItem {
  final String id;
  final String sport;
  final String eventName;
  final String dateLabel;
  final String className;
  final String resultBadge;
  final String judgeName;
  final bool isMajorOrQ;
  final int pointsEarned;
  final double score;
  final String outcome;
  final String notes;

  ShowHistoryItem({
    this.id = '',
    this.sport = '',
    required this.eventName,
    required this.dateLabel,
    required this.className,
    required this.resultBadge,
    required this.judgeName,
    required this.isMajorOrQ,
    this.pointsEarned = 0,
    this.score = 0,
    this.outcome = '',
    this.notes = '',
  });
}

class ReqNode {
  final String label;
  final String badgeText;
  final bool isFinished;
  final ShowHistoryItem? linkedEvent;

  ReqNode({
    required this.label,
    this.badgeText = '',
    required this.isFinished,
    this.linkedEvent,
  });
}

class ScentWorkElementProgress {
  final String code;
  final String elementName;
  final String levelLabel;
  final int legsEarned;
  final int legsRequired;
  final int judgesCount;
  final List<ReqNode> legNodes;

  const ScentWorkElementProgress({
    required this.code,
    required this.elementName,
    required this.levelLabel,
    required this.legsEarned,
    this.legsRequired = 3,
    required this.judgesCount,
    required this.legNodes,
  });

  bool get isEarned => legsEarned >= legsRequired;
}

const Map<String, List<Map<String, String>>> kScentWorkOverallElements = {
  'SWN': [
    {'code': 'SCN', 'element': 'Container', 'level': 'Novice'},
    {'code': 'SIN', 'element': 'Interior', 'level': 'Novice'},
    {'code': 'SEN', 'element': 'Exterior', 'level': 'Novice'},
    {'code': 'SBN', 'element': 'Buried', 'level': 'Novice'},
  ],
  'SWA': [
    {'code': 'SCA', 'element': 'Container', 'level': 'Advanced'},
    {'code': 'SIA', 'element': 'Interior', 'level': 'Advanced'},
    {'code': 'SEA', 'element': 'Exterior', 'level': 'Advanced'},
    {'code': 'SBA', 'element': 'Buried', 'level': 'Advanced'},
  ],
  'SWE': [
    {'code': 'SCE', 'element': 'Container', 'level': 'Excellent'},
    {'code': 'SIE', 'element': 'Interior', 'level': 'Excellent'},
    {'code': 'SEE', 'element': 'Exterior', 'level': 'Excellent'},
    {'code': 'SBE', 'element': 'Buried', 'level': 'Excellent'},
  ],
  'SWM': [
    {'code': 'SCM', 'element': 'Container', 'level': 'Master'},
    {'code': 'SIM', 'element': 'Interior', 'level': 'Master'},
    {'code': 'SEM', 'element': 'Exterior', 'level': 'Master'},
    {'code': 'SBM', 'element': 'Buried', 'level': 'Master'},
  ],
};

const Map<String, Map<String, String>> kScentWorkElementByCode = {
  'SCN': {'element': 'Container', 'level': 'Novice'},
  'SCA': {'element': 'Container', 'level': 'Advanced'},
  'SCE': {'element': 'Container', 'level': 'Excellent'},
  'SCM': {'element': 'Container', 'level': 'Master'},
  'SIN': {'element': 'Interior', 'level': 'Novice'},
  'SIA': {'element': 'Interior', 'level': 'Advanced'},
  'SIE': {'element': 'Interior', 'level': 'Excellent'},
  'SIM': {'element': 'Interior', 'level': 'Master'},
  'SEN': {'element': 'Exterior', 'level': 'Novice'},
  'SEA': {'element': 'Exterior', 'level': 'Advanced'},
  'SEE': {'element': 'Exterior', 'level': 'Excellent'},
  'SEM': {'element': 'Exterior', 'level': 'Master'},
  'SBN': {'element': 'Buried', 'level': 'Novice'},
  'SBA': {'element': 'Buried', 'level': 'Advanced'},
  'SBE': {'element': 'Buried', 'level': 'Excellent'},
  'SBM': {'element': 'Buried', 'level': 'Master'},
  'SHDN': {'element': 'Handler Discrimination', 'level': 'Novice'},
  'SHDA': {'element': 'Handler Discrimination', 'level': 'Advanced'},
  'SHDE': {'element': 'Handler Discrimination', 'level': 'Excellent'},
  'SHDM': {'element': 'Handler Discrimination', 'level': 'Master'},
};

bool isScentWorkOverallCode(String code) =>
    kScentWorkOverallElements.containsKey(code.toUpperCase().trim());

bool _historyMatchesElement(ShowHistoryItem h, String elementCode, String elementName, String levelLabel) {
  final String haystack = '${h.className} ${h.resultBadge} ${h.notes} ${h.eventName}'.toLowerCase();
  final String codeLower = elementCode.toLowerCase();
  final String elemLower = elementName.toLowerCase();
  final String lvlLower = levelLabel.toLowerCase();

  if (RegExp('\\b$codeLower\\b').hasMatch(haystack)) return true;

  final bool hasElem = elemLower == 'handler discrimination'
      ? (haystack.contains('handler') || haystack.contains('discrimination') || RegExp(r'\bshd[naem]?\b').hasMatch(haystack))
      : haystack.contains(elemLower);
  if (!hasElem) return false;

  // Match explicit level or default Novice when level isn't typed in the class label
  if (haystack.contains(lvlLower)) return true;
  final bool hasOtherLevel = ['novice', 'advanced', 'excellent', 'master', 'detective']
      .where((String l) => l != lvlLower)
      .any((String l) => haystack.contains(l));
  return !hasOtherLevel && lvlLower == 'novice';
}

List<ScentWorkElementProgress> buildScentWorkElementsForGoal(
  dynamic dog,
  List<ShowHistoryItem> allHistory,
  String overallCode,
) {
  final String upper = overallCode.toUpperCase().trim();
  final List<Map<String, String>> defs = kScentWorkOverallElements[upper] ?? const [];
  if (defs.isEmpty) return const [];

  final List<ShowHistoryItem> swHistory = allHistory.where((ShowHistoryItem h) {
    final String sp = h.sport.trim().toLowerCase();
    if (sp.isEmpty) {
      return (dog.activeSport ?? '').toString().toLowerCase().contains('scent');
    }
    return sp.contains('scent');
  }).toList();

  return defs.map((Map<String, String> d) {
    final String elCode = d['code']!;
    final String elName = d['element']!;
    final String lvlName = d['level']!;

    final List<ShowHistoryItem> matchingQs = swHistory
        .where((ShowHistoryItem h) =>
            (h.isMajorOrQ || h.outcome.toLowerCase() == 'q') &&
            _historyMatchesElement(h, elCode, elName, lvlName))
        .toList()
        .reversed
        .toList();

    final Set<String> judges = <String>{};
    for (final ShowHistoryItem q in matchingQs) {
      final String j = q.judgeName.trim().toLowerCase();
      if (j.isNotEmpty) judges.add(j);
    }

    int legsCount = matchingQs.length;
    if (swHistory.isEmpty &&
        (dog.targetCode ?? '').toString().toUpperCase() == elCode &&
        (dog.earned is int) &&
        (dog.earned as int) > legsCount) {
      legsCount = dog.earned as int;
    }

    final List<ReqNode> legNodes = List<ReqNode>.generate(3, (int i) {
      final bool done = i < legsCount;
      final ShowHistoryItem? ev = i < matchingQs.length
          ? matchingQs[i]
          : (done && matchingQs.isNotEmpty ? matchingQs.last : null);
      return ReqNode(
        label: '$elName Leg ${i + 1}',
        badgeText: '${i + 1}/3',
        isFinished: done,
        linkedEvent: ev,
      );
    });

    return ScentWorkElementProgress(
      code: elCode,
      elementName: elName,
      levelLabel: lvlName,
      legsEarned: legsCount,
      legsRequired: 3,
      judgesCount: judges.length,
      legNodes: legNodes,
    );
  }).toList();
}

String logKeyForEvent(ShowHistoryItem? ev, String fallbackTitle) {
  if (ev != null && ev.id.isNotEmpty) return ev.id;
  final String name = (ev?.eventName ?? fallbackTitle).trim();
  final String date = (ev?.dateLabel ?? 'Completed').trim();
  return '${name}_$date'.replaceAll(RegExp(r'\s+'), '_');
}

int defaultRequiredForCode(String sport, String code) {
  switch (code.toUpperCase()) {
    case 'CH':
      return 15;
    case 'GCH':
      return 25;
    case 'GCHB':
      return 100;
    case 'GCHS':
      return 200;
    case 'GCHG':
      return 400;
    case 'GCHP':
      return 800;
    case 'SWN':
    case 'SWA':
    case 'SWE':
    case 'SWM':
      return 12;
    case 'SWD':
    case 'MX':
    case 'MXJ':
    case 'RM':
    case 'UDX':
      return 10;
    case 'MACH':
    case 'RACH':
      return 20;
    case 'BCAT':
      return 150;
    case 'DCAT':
      return 500;
    case 'FCAT':
      return 1000;
    case 'THDN':
      return 10;
    case 'THD':
      return 50;
    case 'THDA':
      return 100;
    case 'THDD':
      return 400;
    default:
      return sport == 'conformation' ? 15 : 3;
  }
}

List<ReqNode> buildNodesForGoal(dynamic dog, List<ShowHistoryItem> allHistory, JsonObj goal) {
  final String sport = (goal['sport'] ?? dog.activeSport ?? 'conformation').toString().toLowerCase();
  final String code = (goal['target_code'] ?? dog.targetCode ?? 'CH').toString().toUpperCase();

  // Overall Scent Work titles (SWN, SWA, SWE, SWM) roll up the 4 required elements
  if (isScentWorkOverallCode(code)) {
    final List<ScentWorkElementProgress> elements = buildScentWorkElementsForGoal(dog, allHistory, code);
    return elements.map((ScentWorkElementProgress el) {
      final ShowHistoryItem? lastEv = el.legNodes
          .where((ReqNode n) => n.linkedEvent != null)
          .map((ReqNode n) => n.linkedEvent!)
          .lastOrNull;
      return ReqNode(
        label: '${el.elementName} (${el.code})',
        badgeText: '${el.legsEarned}/3',
        isFinished: el.isEarned,
        linkedEvent: lastEv,
      );
    }).toList();
  }

  final int rawReq = (goal['required_count'] is num) ? (goal['required_count'] as num).toInt() : 0;
  final int reqCount = rawReq > 0 ? rawReq : defaultRequiredForCode(sport, code);

  final Map<String, String>? swElemDef =
      sport == 'scent_work' ? kScentWorkElementByCode[code] : null;

  final List<ShowHistoryItem> sportHistory = allHistory.where((ShowHistoryItem h) {
    final bool sportMatch = h.sport.trim().isEmpty
        ? sport == (dog.activeSport ?? 'conformation').toString().toLowerCase()
        : h.sport.trim().toLowerCase() == sport;
    if (!sportMatch) return false;
    if (swElemDef != null) {
      return _historyMatchesElement(h, code, swElemDef['element']!, swElemDef['level']!);
    }
    if (sport == 'scent_work' && code == 'SWD') {
      final String hay = '${h.className} ${h.resultBadge} ${h.notes}'.toLowerCase();
      return hay.contains('detective') || RegExp(r'\bswd\b').hasMatch(hay);
    }
    return true;
  }).toList();

  final Set<String> seenJudges = <String>{};
  int earnedPtsOrLegs = 0;
  int speedOrChampPts = 0;
  int doubleOrTripleQs = 0;
  int champsDefeatedShows = 0;

  final RegExp ptRegex = RegExp(r'(\d+)\s*-?\s*Pt', caseSensitive: false);
  final RegExp speedRegex = RegExp(r'SpeedPts:(\d+)', caseSensitive: false);
  final RegExp rachPtRegex = RegExp(r'ChampPts:(\d+)', caseSensitive: false);
  final RegExp chDefRegex = RegExp(r'ChDefeated:(\d+)', caseSensitive: false);

  for (final ShowHistoryItem h in sportHistory) {
    final String j = h.judgeName.trim().toLowerCase();
    if (j.isNotEmpty &&
        (sport == 'conformation'
            ? (h.pointsEarned > 0 || h.isMajorOrQ || ptRegex.hasMatch(h.resultBadge))
            : h.isMajorOrQ)) {
      seenJudges.add(j);
    }

    if (sport == 'conformation') {
      int pts = h.pointsEarned;
      if (pts <= 0) {
        final RegExpMatch? m = ptRegex.firstMatch(h.resultBadge);
        if (m != null) pts = int.tryParse(m.group(1) ?? '0') ?? 0;
      }
      earnedPtsOrLegs += pts;

      final RegExpMatch? chM = chDefRegex.firstMatch(h.notes);
      if (chM != null && (int.tryParse(chM.group(1) ?? '0') ?? 0) > 0) {
        champsDefeatedShows++;
      } else if (h.className.toLowerCase().contains('special') || h.className.toLowerCase().contains('breed')) {
        if (pts > 0) champsDefeatedShows++;
      }
    } else if (sport == 'fast_cat' || sport == 'therapy') {
      if (h.pointsEarned > 0) {
        earnedPtsOrLegs += h.pointsEarned;
      } else if (h.isMajorOrQ) {
        earnedPtsOrLegs += 1;
      }
    } else {
      if (h.isMajorOrQ || h.outcome.toLowerCase() == 'q') {
        earnedPtsOrLegs += 1;
        if (h.notes.contains('[2Q]') || h.className.toLowerCase().contains('double q')) {
          doubleOrTripleQs += 1;
        }
        if (h.notes.contains('[3Q]') || h.className.toLowerCase().contains('triple q')) {
          doubleOrTripleQs += 1;
        }
        final RegExpMatch? spM = speedRegex.firstMatch(h.notes);
        if (spM != null) {
          speedOrChampPts += int.tryParse(spM.group(1) ?? '0') ?? 0;
        } else if (h.pointsEarned > 1) {
          speedOrChampPts += h.pointsEarned;
        }
        final RegExpMatch? rpM = rachPtRegex.firstMatch(h.notes);
        if (rpM != null) {
          speedOrChampPts += int.tryParse(rpM.group(1) ?? '0') ?? 0;
        }
      }
    }
  }

  final bool isPrimary = sport == (dog.activeSport ?? '').toString().toLowerCase() &&
      code == (dog.targetCode ?? '').toString().toUpperCase();
  if (isPrimary && swElemDef == null) {
    if ((dog.earned is int) && (dog.earned as int) > earnedPtsOrLegs) {
      earnedPtsOrLegs = dog.earned as int;
    }
    if (dog.judges is Iterable) {
      for (final dynamic j in (dog.judges as Iterable)) {
        final String clean = j.toString().trim().toLowerCase();
        if (clean.isNotEmpty) seenJudges.add(clean);
      }
    }
  }

  final int judgesCount = seenJudges.length;
  final ShowHistoryItem? latestEvent = sportHistory.isNotEmpty ? sportHistory.first : null;

  // 1. CONFORMATION
  if (sport == 'conformation') {
    final int majorsReq = code == 'GCH' ? 3 : 2;
    const int judgesReq = 3;
    final List<ShowHistoryItem> majorEvents = sportHistory
        .where((ShowHistoryItem h) => h.isMajorOrQ || h.resultBadge.toUpperCase().contains('MAJOR'))
        .toList()
        .reversed
        .toList();

    int majorsDoneCount = majorEvents.length;
    if (isPrimary && (dog.majorsEarned is int) && (dog.majorsEarned as int) > majorsDoneCount) {
      majorsDoneCount = dog.majorsEarned as int;
    }

    final List<ReqNode> nodes = <ReqNode>[];
    for (int i = 0; i < majorsReq; i++) {
      final bool done = i < majorsDoneCount;
      final ShowHistoryItem? ev = i < majorEvents.length ? majorEvents[i] : (done ? latestEvent : null);
      final String lbl =
          (done && ev != null && ev.eventName.trim().isNotEmpty) ? ev.eventName.trim() : 'Major ${i + 1}';
      nodes.add(ReqNode(label: lbl, badgeText: '', isFinished: done, linkedEvent: ev));
    }

    nodes.add(ReqNode(
      label: '$earnedPtsOrLegs/$reqCount Points',
      badgeText: '$earnedPtsOrLegs/$reqCount',
      isFinished: earnedPtsOrLegs >= reqCount,
      linkedEvent: latestEvent,
    ));

    nodes.add(ReqNode(
      label: '$judgesCount/$judgesReq Judges',
      badgeText: '$judgesCount/$judgesReq',
      isFinished: judgesCount >= judgesReq,
      linkedEvent: latestEvent,
    ));

    if (code == 'GCH') {
      nodes.add(ReqNode(
        label: '$champsDefeatedShows/3 Ch. Defeated',
        badgeText: '$champsDefeatedShows/3',
        isFinished: champsDefeatedShows >= 3,
        linkedEvent: latestEvent,
      ));
    }
    return nodes;
  }

  // 2. AGILITY MACH / RALLY RACH CHAMPIONSHIPS
  if (code == 'MACH') {
    final int dqs = doubleOrTripleQs > 0 ? doubleOrTripleQs : earnedPtsOrLegs;
    return <ReqNode>[
      ReqNode(label: '$dqs/20 Double Qs', badgeText: '$dqs/20', isFinished: dqs >= 20, linkedEvent: latestEvent),
      ReqNode(
          label: '$speedOrChampPts/750 Speed Pts',
          badgeText: '$speedOrChampPts/750',
          isFinished: speedOrChampPts >= 750,
          linkedEvent: latestEvent),
      ReqNode(
          label: '$judgesCount/3 Judges',
          badgeText: '$judgesCount/3',
          isFinished: judgesCount >= 3,
          linkedEvent: latestEvent),
    ];
  }

  if (code == 'RACH') {
    final int tqs = doubleOrTripleQs > 0 ? doubleOrTripleQs : earnedPtsOrLegs;
    return <ReqNode>[
      ReqNode(label: '$tqs/20 Triple Qs', badgeText: '$tqs/20', isFinished: tqs >= 20, linkedEvent: latestEvent),
      ReqNode(
          label: '$speedOrChampPts/300 Champ Pts',
          badgeText: '$speedOrChampPts/300',
          isFinished: speedOrChampPts >= 300,
          linkedEvent: latestEvent),
      ReqNode(
          label: '$judgesCount/3 Judges',
          badgeText: '$judgesCount/3',
          isFinished: judgesCount >= 3,
          linkedEvent: latestEvent),
    ];
  }

  // 3. FAST CAT & THERAPY
  if (sport == 'fast_cat') {
    return <ReqNode>[
      ReqNode(
          label: '$earnedPtsOrLegs/$reqCount Speed Pts',
          badgeText: '$earnedPtsOrLegs/$reqCount',
          isFinished: earnedPtsOrLegs >= reqCount,
          linkedEvent: latestEvent),
    ];
  }
  if (sport == 'therapy') {
    return <ReqNode>[
      ReqNode(
          label: '$earnedPtsOrLegs/$reqCount Visits',
          badgeText: '$earnedPtsOrLegs/$reqCount',
          isFinished: earnedPtsOrLegs >= reqCount,
          linkedEvent: latestEvent),
    ];
  }

  // 4. STANDARD PERFORMANCE LEGS (Rally, Obedience, Agility, Scent Work Elements & Detective)
  // AKC Scent Work element titles (SCN-SHDM) require 3 Qs with NO multi-judge minimum; only SWD Detective requires 2 judges.
  final int judgesReq = sport == 'obedience'
      ? 3
      : (sport == 'scent_work' && code != 'SWD' ? 0 : 2);

  final List<ShowHistoryItem> qEvents = sportHistory
      .where((ShowHistoryItem h) => h.isMajorOrQ || h.outcome.toLowerCase() == 'q')
      .toList()
      .reversed
      .toList();

  final List<ReqNode> perfNodes = <ReqNode>[];
  if (reqCount <= 5) {
    for (int i = 0; i < reqCount; i++) {
      final bool done = i < qEvents.length || i < earnedPtsOrLegs;
      final ShowHistoryItem? ev = i < qEvents.length ? qEvents[i] : (done ? latestEvent : null);
      final String lbl =
          (done && ev != null && ev.eventName.trim().isNotEmpty) ? ev.eventName.trim() : 'Leg ${i + 1} (Q)';
      perfNodes.add(ReqNode(label: lbl, badgeText: '', isFinished: done, linkedEvent: ev));
    }
  } else {
    perfNodes.add(ReqNode(
      label: '$earnedPtsOrLegs/$reqCount Qualifying Legs',
      badgeText: '$earnedPtsOrLegs/$reqCount',
      isFinished: earnedPtsOrLegs >= reqCount,
      linkedEvent: latestEvent,
    ));
  }

  if (judgesReq > 1) {
    perfNodes.add(ReqNode(
      label: '$judgesCount/$judgesReq Judges',
      badgeText: '$judgesCount/$judgesReq',
      isFinished: judgesCount >= judgesReq,
      linkedEvent: latestEvent,
    ));
  }

  return perfNodes;
}