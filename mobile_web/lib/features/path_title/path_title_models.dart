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
  final int rawReq = (goal['required_count'] is num) ? (goal['required_count'] as num).toInt() : 0;
  final int reqCount = rawReq > 0 ? rawReq : defaultRequiredForCode(sport, code);

  final List<ShowHistoryItem> sportHistory = allHistory.where((ShowHistoryItem h) {
    if (h.sport.trim().isEmpty) {
      return sport == (dog.activeSport ?? 'conformation').toString().toLowerCase();
    }
    return h.sport.trim().toLowerCase() == sport;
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
  if (isPrimary) {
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

  // 4. STANDARD PERFORMANCE LEGS (Rally, Obedience, Agility, Scent Work)
  final int judgesReq = sport == 'obedience' ? 3 : 2;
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

  perfNodes.add(ReqNode(
    label: '$judgesCount/$judgesReq Judges',
    badgeText: '$judgesCount/$judgesReq',
    isFinished: judgesCount >= judgesReq,
    linkedEvent: latestEvent,
  ));

  return perfNodes;
}