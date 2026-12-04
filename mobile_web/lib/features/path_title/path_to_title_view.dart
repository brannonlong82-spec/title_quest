import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../models/dog_profile.dart';
import 'show_event_album_dialog.dart';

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

class _ReqNode {
  final String label;
  final String badgeText;
  final bool isFinished;
  final ShowHistoryItem? linkedEvent;

  _ReqNode({
    required this.label,
    this.badgeText = '',
    required this.isFinished,
    this.linkedEvent,
  });
}

class PathToTitleView extends StatefulWidget {
  final TitleQuestApi? api;
  final String currentTier;
  final VoidCallback? onOpenSubscription;
  final List<dynamic> dogs;
  final int selectedDogIdx;
  final ValueChanged<int> onSelectDog;
  final JsonObj? roadmap;
  final bool loadingRoadmap;
  final Map<String, List<ShowHistoryItem>> historyByDogId;
  final VoidCallback onOpenQuickLog;
  final Future<void> Function(String logId)? onDeleteLog;
  final Future<void> Function()? onRefreshRoster;
  final VoidCallback onFindEvent;

  const PathToTitleView({
    super.key,
    this.api,
    this.currentTier = 'beta',
    this.onOpenSubscription,
    required this.dogs,
    required this.selectedDogIdx,
    required this.onSelectDog,
    this.roadmap,
    this.loadingRoadmap = false,
    required this.historyByDogId,
    required this.onOpenQuickLog,
    this.onDeleteLog,
    this.onRefreshRoster,
    required this.onFindEvent,
  });

  @override
  State<PathToTitleView> createState() => _PathToTitleViewState();
}

class _PathToTitleViewState extends State<PathToTitleView> {
  bool _watermarkFreePro = false;
  String _goalFilterCode = '__ALL__';
  final Map<String, List<JsonObj>> _liveGoalsOverride = <String, List<JsonObj>>{};
  final Map<String, Map<String, int>> _albumCountsByDogId = <String, Map<String, int>>{};
  String _lastSyncedDogId = '';

  @override
  void initState() {
    super.initState();
    _syncCurrentDogData();
  }

  @override
  void didUpdateWidget(covariant PathToTitleView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.dogs.isNotEmpty) {
      final int safeIdx = widget.selectedDogIdx.clamp(0, widget.dogs.length - 1);
      final String dogId = (widget.dogs[safeIdx].id ?? '').toString();
      if (dogId != _lastSyncedDogId || oldWidget.dogs != widget.dogs) {
        _syncCurrentDogData();
      }
    }
  }

  Future<void> _syncCurrentDogData() async {
    if (widget.dogs.isEmpty) return;
    final int safeIdx = widget.selectedDogIdx.clamp(0, widget.dogs.length - 1);
    final dynamic dog = widget.dogs[safeIdx];
    final String dogId = (dog.id ?? '').toString();
    _lastSyncedDogId = dogId;

    if (widget.api != null && dogId.isNotEmpty) {
      try {
        final List<JsonObj> freshGoals = await widget.api!.fetchDogGoals(dogId);
        if (mounted && freshGoals.isNotEmpty) {
          setState(() {
            _liveGoalsOverride[dogId] = freshGoals;
            if (dog is DogProfile) {
              dog.goals = freshGoals;
            }
          });
        }
      } catch (_) {}
      await _refreshAlbumCounts(dogId);
    }
  }

  List<JsonObj> _goalsForDog(dynamic dog) {
    final String dogId = (dog.id ?? '').toString();
    if (_liveGoalsOverride.containsKey(dogId) && _liveGoalsOverride[dogId]!.isNotEmpty) {
      return _liveGoalsOverride[dogId]!;
    }
    if (dog is DogProfile && dog.goals.isNotEmpty) {
      return dog.goals;
    }
    return <JsonObj>[
      <String, dynamic>{
        'sport': (dog.activeSport ?? 'conformation').toString(),
        'target_code': (dog.targetCode ?? 'CH').toString(),
        'target_name': (dog.targetName ?? 'Champion').toString(),
        'required_count': (dog.requiredCount is int) ? dog.requiredCount : 15,
      }
    ];
  }

  int _defaultRequiredForCode(String sport, String code) {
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

  List<_ReqNode> _buildNodesForGoal(dynamic dog, List<ShowHistoryItem> allHistory, JsonObj goal) {
    final String sport = (goal['sport'] ?? dog.activeSport ?? 'conformation').toString().toLowerCase();
    final String code = (goal['target_code'] ?? dog.targetCode ?? 'CH').toString().toUpperCase();
    final int rawReq = (goal['required_count'] is num) ? (goal['required_count'] as num).toInt() : 0;
    final int reqCount = rawReq > 0 ? rawReq : _defaultRequiredForCode(sport, code);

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
      if (j.isNotEmpty && (sport == 'conformation' ? (h.pointsEarned > 0 || h.isMajorOrQ || ptRegex.hasMatch(h.resultBadge)) : h.isMajorOrQ)) {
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

    // Include server-aggregated primary stats if greater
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

      final List<_ReqNode> nodes = <_ReqNode>[];
      for (int i = 0; i < majorsReq; i++) {
        final bool done = i < majorsDoneCount;
        final ShowHistoryItem? ev = i < majorEvents.length ? majorEvents[i] : (done ? latestEvent : null);
        final String lbl = (done && ev != null && ev.eventName.trim().isNotEmpty)
            ? ev.eventName.trim()
            : 'Major ${i + 1}';
        nodes.add(_ReqNode(label: lbl, badgeText: '', isFinished: done, linkedEvent: ev));
      }

      nodes.add(_ReqNode(
        label: '$earnedPtsOrLegs/$reqCount Points',
        badgeText: '$earnedPtsOrLegs/$reqCount',
        isFinished: earnedPtsOrLegs >= reqCount,
        linkedEvent: latestEvent,
      ));

      nodes.add(_ReqNode(
        label: '$judgesCount/$judgesReq Judges',
        badgeText: '$judgesCount/$judgesReq',
        isFinished: judgesCount >= judgesReq,
        linkedEvent: latestEvent,
      ));

      if (code == 'GCH') {
        nodes.add(_ReqNode(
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
      return <_ReqNode>[
        _ReqNode(
          label: '$dqs/20 Double Qs',
          badgeText: '$dqs/20',
          isFinished: dqs >= 20,
          linkedEvent: latestEvent,
        ),
        _ReqNode(
          label: '$speedOrChampPts/750 Speed Pts',
          badgeText: '$speedOrChampPts/750',
          isFinished: speedOrChampPts >= 750,
          linkedEvent: latestEvent,
        ),
        _ReqNode(
          label: '$judgesCount/3 Judges',
          badgeText: '$judgesCount/3',
          isFinished: judgesCount >= 3,
          linkedEvent: latestEvent,
        ),
      ];
    }

    if (code == 'RACH') {
      final int tqs = doubleOrTripleQs > 0 ? doubleOrTripleQs : earnedPtsOrLegs;
      return <_ReqNode>[
        _ReqNode(
          label: '$tqs/20 Triple Qs',
          badgeText: '$tqs/20',
          isFinished: tqs >= 20,
          linkedEvent: latestEvent,
        ),
        _ReqNode(
          label: '$speedOrChampPts/300 Champ Pts',
          badgeText: '$speedOrChampPts/300',
          isFinished: speedOrChampPts >= 300,
          linkedEvent: latestEvent,
        ),
        _ReqNode(
          label: '$judgesCount/3 Judges',
          badgeText: '$judgesCount/3',
          isFinished: judgesCount >= 3,
          linkedEvent: latestEvent,
        ),
      ];
    }

    // 3. FAST CAT & THERAPY
    if (sport == 'fast_cat') {
      return <_ReqNode>[
        _ReqNode(
          label: '$earnedPtsOrLegs/$reqCount Speed Pts',
          badgeText: '$earnedPtsOrLegs/$reqCount',
          isFinished: earnedPtsOrLegs >= reqCount,
          linkedEvent: latestEvent,
        ),
      ];
    }
    if (sport == 'therapy') {
      return <_ReqNode>[
        _ReqNode(
          label: '$earnedPtsOrLegs/$reqCount Visits',
          badgeText: '$earnedPtsOrLegs/$reqCount',
          isFinished: earnedPtsOrLegs >= reqCount,
          linkedEvent: latestEvent,
        ),
      ];
    }

    // 4. STANDARD PERFORMANCE LEGS (Rally, Obedience, Agility, Scent Work)
    final int judgesReq = sport == 'obedience' ? 3 : 2;
    final List<ShowHistoryItem> qEvents = sportHistory
        .where((ShowHistoryItem h) => h.isMajorOrQ || h.outcome.toLowerCase() == 'q')
        .toList()
        .reversed
        .toList();

    final List<_ReqNode> perfNodes = <_ReqNode>[];
    if (reqCount <= 5) {
      for (int i = 0; i < reqCount; i++) {
        final bool done = i < qEvents.length || i < earnedPtsOrLegs;
        final ShowHistoryItem? ev = i < qEvents.length ? qEvents[i] : (done ? latestEvent : null);
        final String lbl = (done && ev != null && ev.eventName.trim().isNotEmpty)
            ? ev.eventName.trim()
            : 'Leg ${i + 1} (Q)';
        perfNodes.add(_ReqNode(label: lbl, badgeText: '', isFinished: done, linkedEvent: ev));
      }
    } else {
      perfNodes.add(_ReqNode(
        label: '$earnedPtsOrLegs/$reqCount Qualifying Legs',
        badgeText: '$earnedPtsOrLegs/$reqCount',
        isFinished: earnedPtsOrLegs >= reqCount,
        linkedEvent: latestEvent,
      ));
    }

    perfNodes.add(_ReqNode(
      label: '$judgesCount/$judgesReq Judges',
      badgeText: '$judgesCount/$judgesReq',
      isFinished: judgesCount >= judgesReq,
      linkedEvent: latestEvent,
    ));

    return perfNodes;
  }

  String _logKeyForEvent(ShowHistoryItem? ev, String fallbackTitle) {
    if (ev != null && ev.id.isNotEmpty) return ev.id;
    final String name = (ev?.eventName ?? fallbackTitle).trim();
    final String date = (ev?.dateLabel ?? 'Completed').trim();
    return '${name}_$date'.replaceAll(RegExp(r'\s+'), '_');
  }

  Future<void> _refreshAlbumCounts(String dogId) async {
    if (widget.api == null || dogId.isEmpty) return;
    try {
      final List<JsonObj> allItems = await widget.api!.fetchShowAlbum(dogId);
      final Map<String, int> counts = <String, int>{};
      for (final JsonObj it in allItems) {
        final String k = (it['log_key'] ?? '').toString();
        if (k.isNotEmpty) counts[k] = (counts[k] ?? 0) + 1;
      }
      if (mounted) {
        setState(() => _albumCountsByDogId[dogId] = counts);
      }
    } catch (_) {}
  }

  Future<void> _openHistoryEventCard(dynamic dog, ShowHistoryItem item) async {
    final String dogId = (dog.id ?? '').toString();
    final String logKey = _logKeyForEvent(item, item.eventName);

    await showDialog<void>(
      context: context,
      builder: (_) => ShowEventAlbumDialog(
        api: widget.api,
        dogId: dogId,
        dogCallName: (dog.callName ?? 'Dog').toString(),
        dogSex: (dog.sex ?? 'M').toString(),
        nodeTitle: item.eventName,
        logId: item.id,
        sport: item.sport.isNotEmpty ? item.sport : (dog.activeSport ?? 'conformation').toString(),
        eventName: item.eventName,
        dateLabel: item.dateLabel,
        className: item.className,
        judgeName: item.judgeName.isNotEmpty ? item.judgeName : 'AKC Judge',
        resultBadge: item.resultBadge,
        pointsEarned: item.pointsEarned,
        score: item.score,
        outcome: item.outcome,
        notes: item.notes,
        isMajorOrQ: item.isMajorOrQ,
        logKey: logKey,
        onLogUpdated: widget.onRefreshRoster,
      ),
    );
    await _refreshAlbumCounts(dogId);
  }

  Future<void> _showEventDetailsDialog(dynamic dog, _ReqNode node) async {
    if (node.linkedEvent != null) {
      await _openHistoryEventCard(dog, node.linkedEvent!);
      return;
    }
    final String dogId = (dog.id ?? '').toString();
    final String logKey = _logKeyForEvent(null, node.label);

    await showDialog<void>(
      context: context,
      builder: (_) => ShowEventAlbumDialog(
        api: widget.api,
        dogId: dogId,
        dogCallName: (dog.callName ?? 'Dog').toString(),
        dogSex: (dog.sex ?? 'M').toString(),
        nodeTitle: node.label,
        eventName: node.label,
        dateLabel: 'Completed',
        className: (dog.activeSport ?? 'conformation').toString().toUpperCase(),
        judgeName: 'AKC Judge',
        resultBadge: 'Requirement Met',
        isMajorOrQ: node.isFinished,
        logKey: logKey,
        onLogUpdated: widget.onRefreshRoster,
      ),
    );
    await _refreshAlbumCounts(dogId);
  }

  Future<void> _handleAddGoal(dynamic dog, List<JsonObj> currentGoals) async {
    final int maxGoals = maxGoalsPerDogForSubscriptionTier(widget.currentTier);
    if (currentGoals.length >= maxGoals) {
      if (widget.onOpenSubscription != null) {
        widget.onOpenSubscription!();
      }
      return;
    }

    final Map<String, dynamic>? chosen = await showAddGoalPathDialog(context, (dog.callName ?? 'Dog').toString());
    if (chosen == null || widget.api == null) return;

    final String dogId = (dog.id ?? '').toString();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      await widget.api!.addDogGoal(dogId, chosen);
      await _syncCurrentDogData();
      if (widget.onRefreshRoster != null) {
        await widget.onRefreshRoster!();
      }
      setState(() => _goalFilterCode = '__ALL__');
      messenger.showSnackBar(
        SnackBar(content: Text('Added ${chosen['target_code']} (${chosen['target_name']}) path for ${dog.callName}!')),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not add goal path: $e')));
    }
  }

  Future<void> _handleDeleteGoal(dynamic dog, String goalId) async {
    if (widget.api == null || goalId.isEmpty || goalId.startsWith('primary-')) return;
    final String dogId = (dog.id ?? '').toString();
    try {
      await widget.api!.deleteDogGoal(dogId, goalId);
      await _syncCurrentDogData();
      if (widget.onRefreshRoster != null) {
        await widget.onRefreshRoster!();
      }
      setState(() => _goalFilterCode = '__ALL__');
    } catch (_) {}
  }

  void _showTitleBragModal(dynamic dog, JsonObj goal) {
    final String sport = (goal['sport'] ?? dog.activeSport ?? 'conformation').toString().toLowerCase();
    final String code = (goal['target_code'] ?? dog.targetCode ?? 'CH').toString().toUpperCase();
    final bool isConf = sport == 'conformation';
    final int req = (goal['required_count'] is num)
        ? (goal['required_count'] as num).toInt()
        : _defaultRequiredForCode(sport, code);

    showDialog<void>(
      context: context,
      builder: (BuildContext ctx) => StatefulBuilder(
        builder: (BuildContext ctx, StateSetter setDialogState) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('Brag Card • $code', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                    IconButton(onPressed: () => Navigator.pop(ctx), icon: const Icon(Icons.close)),
                  ],
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    gradient: const LinearGradient(
                      colors: [Color(0xFF0F172A), Color(0xFF1E3A8A), Color(0xFF2563EB)],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(color: Colors.amber.shade400, borderRadius: BorderRadius.circular(20)),
                            child: Text('CHASE TO $code', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 11, color: Colors.black)),
                          ),
                          Text((dog.socialHandle ?? '').toString(), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(dog.callName.toString().toUpperCase(), style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900)),
                      Text(dog.registeredName.toString(), style: const TextStyle(color: Colors.white70, fontSize: 13)),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _bragStat('${dog.earned}/$req', isConf ? 'POINTS' : 'LEGS/PTS'),
                            _bragStat(isConf ? '${dog.majorsEarned}' : '${(dog.judges as List).length}', isConf ? 'MAJORS' : 'JUDGES'),
                            _bragStat('${dog.showsEntered}', 'SHOWS'),
                          ],
                        ),
                      ),
                      if (!_watermarkFreePro) ...[
                        const SizedBox(height: 12),
                        const Align(
                          alignment: Alignment.centerRight,
                          child: Text('Tracked with Title Quest', style: TextStyle(color: Colors.white54, fontSize: 11, fontStyle: FontStyle.italic)),
                        ),
                      ],
                    ],
                  ),
                ),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Remove Watermark (Silver / Gold Perk)', style: TextStyle(fontSize: 13)),
                  value: _watermarkFreePro,
                  onChanged: (bool v) => setDialogState(() => _watermarkFreePro = v),
                ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Brag Card for ${dog.callName} ($code) ready to share!')),
                      );
                    },
                    icon: const Icon(Icons.share),
                    label: const Text('Share to Instagram / Facebook'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _bragStat(String value, String label) {
    return Column(
      children: [
        Text(value, style: const TextStyle(color: Colors.amberAccent, fontSize: 18, fontWeight: FontWeight.w900)),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _buildConnector(bool active) {
    return Container(
      width: 40,
      height: 4,
      margin: const EdgeInsets.only(top: 66),
      decoration: BoxDecoration(
        color: active ? const Color(0xFF16A34A) : const Color(0xFFCBD5E1),
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }

  Widget _buildGoalPathCard(dynamic dog, List<ShowHistoryItem> history, JsonObj goal) {
    final String code = (goal['target_code'] ?? dog.targetCode ?? 'CH').toString().toUpperCase();
    final String name = (goal['target_name'] ?? dog.targetName ?? code).toString();
    final String sport = (goal['sport'] ?? dog.activeSport ?? 'conformation').toString().toUpperCase();
    final List<_ReqNode> reqNodes = _buildNodesForGoal(dog, history, goal);
    final bool allFinished = reqNodes.isNotEmpty && reqNodes.every((_ReqNode n) => n.isFinished);

    return Card(
      margin: const EdgeInsets.only(bottom: 14),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        spacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${dog.callName} — Path to $code',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFDBEAFE),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              sport.replaceAll('_', ' '),
                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: Color(0xFF1E3A8A)),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$name • ${dog.registeredName} • ${history.length} Logged Show(s)',
                        style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
                      ),
                    ],
                  ),
                ),
                FilledButton.icon(
                  onPressed: () => _showTitleBragModal(dog, goal),
                  icon: const Icon(Icons.auto_awesome, size: 16),
                  label: const Text('Brag Card'),
                ),
              ],
            ),
            const SizedBox(height: 18),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // START NODE: DOG
                    SizedBox(
                      width: 92,
                      child: Column(
                        children: [
                          SizedBox(
                            height: 36,
                            child: Center(
                              child: Text(
                                dog.callName.toString(),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          CircleAvatar(
                            radius: 24,
                            backgroundColor: const Color(0xFF1E3A8A),
                            child: Text(
                              dog.callName.toString().isNotEmpty ? dog.callName.toString()[0] : '?',
                              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                            ),
                          ),
                          const SizedBox(height: 8),
                          const Text('Start', style: TextStyle(fontSize: 11, color: Colors.blueGrey)),
                        ],
                      ),
                    ),

                    // REQUIREMENT NODES
                    for (final _ReqNode node in reqNodes) ...[
                      _buildConnector(node.isFinished),
                      SizedBox(
                        width: 144,
                        child: Column(
                          children: [
                            SizedBox(
                              height: 36,
                              child: Center(
                                child: Text(
                                  node.label,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, height: 1.2),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            InkWell(
                              borderRadius: BorderRadius.circular(26),
                              onTap: node.isFinished
                                  ? () => _showEventDetailsDialog(dog, node)
                                  : widget.onFindEvent,
                              child: Container(
                                width: 48,
                                height: 48,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: node.isFinished ? const Color(0xFF16A34A) : Colors.white,
                                  border: Border.all(
                                    color: node.isFinished ? const Color(0xFF16A34A) : const Color(0xFF0F172A),
                                    width: 3,
                                  ),
                                ),
                                child: Center(
                                  child: node.isFinished
                                      ? const Icon(Icons.check, color: Colors.white, size: 22)
                                      : node.badgeText.isNotEmpty
                                          ? Padding(
                                              padding: const EdgeInsets.symmetric(horizontal: 5),
                                              child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Text(
                                                  node.badgeText,
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w900,
                                                    color: Color(0xFF0F172A),
                                                  ),
                                                ),
                                              ),
                                            )
                                          : const Icon(Icons.search, color: Color(0xFF475569), size: 20),
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              node.isFinished ? 'Finished' : 'Incomplete',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: node.isFinished ? const Color(0xFF15803D) : Colors.deepOrange.shade700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            TextButton(
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: node.isFinished
                                  ? () => _showEventDetailsDialog(dog, node)
                                  : widget.onFindEvent,
                              child: Text(
                                node.isFinished ? 'Click here to\nview event' : 'Click here to\nfind an event',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 11, decoration: TextDecoration.underline),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // END NODE: GOAL
                    _buildConnector(allFinished),
                    SizedBox(
                      width: 104,
                      child: Column(
                        children: [
                          SizedBox(
                            height: 36,
                            child: Center(
                              child: Text(
                                'Goal: $code',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13),
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: allFinished ? Colors.amber.shade400 : Colors.amber.shade50,
                              border: Border.all(color: Colors.amber.shade800, width: 3),
                            ),
                            child: Icon(Icons.emoji_events, color: Colors.amber.shade900, size: 22),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            name,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.blueGrey),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (widget.dogs.isEmpty) {
      return const Center(child: Text('Add a dog on My Team to view their Path to Title.'));
    }

    final int safeIdx = widget.selectedDogIdx.clamp(0, widget.dogs.length - 1);
    final dynamic dog = widget.dogs[safeIdx];
    final String dogId = (dog.id ?? '').toString();
    final List<ShowHistoryItem> history = widget.historyByDogId[dogId] ?? const <ShowHistoryItem>[];
    final List<JsonObj> allGoals = _goalsForDog(dog);

    final List<JsonObj> visibleGoals = _goalFilterCode == '__ALL__'
        ? allGoals
        : allGoals.where((JsonObj g) => (g['target_code'] ?? '').toString().toUpperCase() == _goalFilterCode).toList();
    final List<JsonObj> goalsToRender = visibleGoals.isNotEmpty ? visibleGoals : allGoals;

    final int maxGoals = maxGoalsPerDogForSubscriptionTier(widget.currentTier);
    final String capLabel = maxGoals >= 9999 ? '∞' : '$maxGoals';

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
      children: [
        // 1. Dog Selector Strip
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: List.generate(widget.dogs.length, (int i) {
              final dynamic d = widget.dogs[i];
              final List<JsonObj> dGoals = _goalsForDog(d);
              final String codesLabel = dGoals.map((JsonObj g) => (g['target_code'] ?? '').toString()).where((String s) => s.isNotEmpty).join(' • ');
              return Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: Text('${d.callName} (${codesLabel.isNotEmpty ? codesLabel : d.targetCode})'),
                  selected: safeIdx == i,
                  onSelected: (_) {
                    setState(() => _goalFilterCode = '__ALL__');
                    widget.onSelectDog(i);
                  },
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 10),

        // 2. Multi-Goal Path Bar (Synced across platforms via dog_goals)
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Active Goal Paths (${allGoals.length} / $capLabel)',
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF334155)),
                  ),
                  FilledButton.tonalIcon(
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    ),
                    onPressed: () => _handleAddGoal(dog, allGoals),
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Add Goal Path', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (allGoals.length > 1)
                    ChoiceChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(
                        'All Paths (${allGoals.length})',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                      selected: _goalFilterCode == '__ALL__',
                      onSelected: (_) => setState(() => _goalFilterCode = '__ALL__'),
                    ),
                  ...allGoals.map((JsonObj g) {
                    final String code = (g['target_code'] ?? '').toString().toUpperCase();
                    final String name = (g['target_name'] ?? code).toString();
                    final String sport = (g['sport'] ?? '').toString().toUpperCase().replaceAll('_', ' ');
                    final String goalId = (g['id'] ?? '').toString();
                    final bool selected = _goalFilterCode == code;

                    return InputChip(
                      visualDensity: VisualDensity.compact,
                      selected: selected,
                      selectedColor: const Color(0xFFDBEAFE),
                      avatar: Icon(
                        Icons.flag,
                        size: 15,
                        color: selected ? const Color(0xFF1E3A8A) : Colors.teal.shade700,
                      ),
                      label: Text(
                        '$code • $name ($sport)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                        ),
                      ),
                      onPressed: () => setState(() {
                        _goalFilterCode = (_goalFilterCode == code && allGoals.length > 1) ? '__ALL__' : code;
                      }),
                      onDeleted: (allGoals.length > 1 && goalId.isNotEmpty && !goalId.startsWith('primary-'))
                          ? () => _handleDeleteGoal(dog, goalId)
                          : null,
                    );
                  }),
                ],
              ),
            ],
          ),
        ),

        // 3. Render Dedicated Horizontal Path Card for EACH Active Goal!
        ...goalsToRender.map((JsonObj g) => _buildGoalPathCard(dog, history, g)),

        const SizedBox(height: 6),

        // 4. Logged Events & Certificates (Every Major & Minor Show Opens Show Card + Album)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Logged Events & Certificates', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  Text(
                    'Tap any event card below to view/edit show details, add photos, or attach certificates',
                    style: TextStyle(fontSize: 11, color: Colors.blueGrey),
                  ),
                ],
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: widget.onOpenQuickLog,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Log Show'),
            ),
          ],
        ),
        const SizedBox(height: 8),

        if (history.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No shows logged yet for this dog. Tap + Log Show to record results across your active paths!'),
            ),
          )
        else
          ...history.map((ShowHistoryItem item) {
            final String itemKey = _logKeyForEvent(item, item.eventName);
            final int albumCount = _albumCountsByDogId[dogId]?[itemKey] ?? 0;

            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _openHistoryEventCard(dog, item),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: item.isMajorOrQ ? Colors.green.shade100 : Colors.blueGrey.shade100,
                        child: Icon(
                          item.isMajorOrQ ? Icons.emoji_events : Icons.pets,
                          color: item.isMajorOrQ ? Colors.green.shade800 : Colors.blueGrey.shade700,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    item.eventName,
                                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (item.sport.isNotEmpty) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF1F5F9),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      item.sport.toUpperCase().replaceAll('_', ' '),
                                      style: const TextStyle(fontSize: 9, fontWeight: FontWeight.w800, color: Color(0xFF475569)),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${item.dateLabel} • ${item.className} • Judge ${item.judgeName}',
                              style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                            ),
                            if (item.notes.trim().isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                item.notes.trim(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 11, color: Colors.blueGrey, fontStyle: FontStyle.italic),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: albumCount > 0 ? const Color(0xFFDBEAFE) : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: albumCount > 0 ? const Color(0xFF93C5FD) : const Color(0xFFCBD5E1),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.photo_library_outlined,
                                  size: 13,
                                  color: albumCount > 0 ? const Color(0xFF1E3A8A) : const Color(0xFF475569),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  albumCount > 0 ? 'Album ($albumCount)' : 'Open Card',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: albumCount > 0 ? const Color(0xFF1E3A8A) : const Color(0xFF475569),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Chip(
                            visualDensity: VisualDensity.compact,
                            backgroundColor: item.isMajorOrQ ? Colors.amber.shade200 : Colors.grey.shade200,
                            label: Text(
                              item.resultBadge,
                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11),
                            ),
                          ),
                          if (widget.onDeleteLog != null && item.id.isNotEmpty)
                            IconButton(
                              tooltip: 'Delete log',
                              icon: Icon(Icons.delete_outline, size: 18, color: Colors.red.shade400),
                              onPressed: () async {
                                final bool? ok = await showDialog<bool>(
                                  context: context,
                                  builder: (BuildContext ctx) => AlertDialog(
                                    title: const Text('Delete Show Log?'),
                                    content: Text('Remove "${item.eventName}" from this dog\'s history?'),
                                    actions: [
                                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
                                      FilledButton(
                                        style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
                                        onPressed: () => Navigator.pop(ctx, true),
                                        child: const Text('Delete'),
                                      ),
                                    ],
                                  ),
                                );
                                if (ok == true) {
                                  await widget.onDeleteLog!(item.id);
                                }
                              },
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            );
          }),
      ],
    );
  }
}

Future<Map<String, dynamic>?> showAddGoalPathDialog(BuildContext context, String dogName) {
  const List<Map<String, dynamic>> presets = <Map<String, dynamic>>[
    {'sport': 'conformation', 'code': 'CH', 'name': 'Champion', 'req': 15},
    {'sport': 'conformation', 'code': 'GCH', 'name': 'Grand Champion', 'req': 25},
    {'sport': 'conformation', 'code': 'GCHB', 'name': 'Grand Champion Bronze', 'req': 100},
    {'sport': 'conformation', 'code': 'GCHS', 'name': 'Grand Champion Silver', 'req': 200},
    {'sport': 'conformation', 'code': 'GCHG', 'name': 'Grand Champion Gold', 'req': 400},
    {'sport': 'conformation', 'code': 'GCHP', 'name': 'Grand Champion Platinum', 'req': 800},
    {'sport': 'agility', 'code': 'NA', 'name': 'Novice Agility', 'req': 3},
    {'sport': 'agility', 'code': 'OA', 'name': 'Open Agility', 'req': 3},
    {'sport': 'agility', 'code': 'AX', 'name': 'Agility Excellent', 'req': 3},
    {'sport': 'agility', 'code': 'MX', 'name': 'Master Agility Excellent', 'req': 10},
    {'sport': 'agility', 'code': 'MACH', 'name': 'Master Agility Champion', 'req': 20},
    {'sport': 'rally', 'code': 'RN', 'name': 'Rally Novice', 'req': 3},
    {'sport': 'rally', 'code': 'RA', 'name': 'Rally Advanced', 'req': 3},
    {'sport': 'rally', 'code': 'RE', 'name': 'Rally Excellent', 'req': 3},
    {'sport': 'rally', 'code': 'RM', 'name': 'Rally Master', 'req': 10},
    {'sport': 'rally', 'code': 'RACH', 'name': 'Rally Champion', 'req': 20},
    {'sport': 'obedience', 'code': 'CD', 'name': 'Companion Dog', 'req': 3},
    {'sport': 'obedience', 'code': 'CDX', 'name': 'Companion Dog Excellent', 'req': 3},
    {'sport': 'obedience', 'code': 'UD', 'name': 'Utility Dog', 'req': 3},
    {'sport': 'scent_work', 'code': 'SCN', 'name': 'Scent Work Container Novice', 'req': 3},
    {'sport': 'scent_work', 'code': 'SCA', 'name': 'Scent Work Container Advanced', 'req': 3},
    {'sport': 'scent_work', 'code': 'SCE', 'name': 'Scent Work Container Excellent', 'req': 3},
    {'sport': 'fast_cat', 'code': 'BCAT', 'name': 'BCAT (150 Pts)', 'req': 150},
    {'sport': 'fast_cat', 'code': 'DCAT', 'name': 'DCAT (500 Pts)', 'req': 500},
    {'sport': 'fast_cat', 'code': 'FCAT', 'name': 'FCAT (1000 Pts)', 'req': 1000},
    {'sport': 'therapy', 'code': 'THD', 'name': 'Therapy Dog (50 Visits)', 'req': 50},
    {'sport': 'therapy', 'code': 'THDA', 'name': 'Therapy Dog Advanced (100 Visits)', 'req': 100},
    {'sport': 'therapy', 'code': 'THDD', 'name': 'Therapy Dog Distinguished (400 Visits)', 'req': 400},
  ];

  Map<String, dynamic> selectedPreset = presets.first;
  bool setAsPrimary = false;

  return showDialog<Map<String, dynamic>>(
    context: context,
    builder: (BuildContext ctx) => StatefulBuilder(
      builder: (BuildContext ctx, StateSetter setDialogState) => AlertDialog(
        title: Text('Add Title Goal Path for $dogName'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DropdownButtonFormField<Map<String, dynamic>>(
              initialValue: selectedPreset,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Select AKC Title Goal', border: OutlineInputBorder()),
              items: presets
                  .map((Map<String, dynamic> p) => DropdownMenuItem<Map<String, dynamic>>(
                        value: p,
                        child: Text('${p['code']} — ${p['name']} (${p['sport'].toString().toUpperCase()})'),
                      ))
                  .toList(),
              onChanged: (Map<String, dynamic>? val) {
                if (val != null) setDialogState(() => selectedPreset = val);
              },
            ),
            const SizedBox(height: 12),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: setAsPrimary,
              onChanged: (bool? v) => setDialogState(() => setAsPrimary = v ?? false),
              title: const Text('Also make this the primary headline goal on My Team', style: TextStyle(fontSize: 13)),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx, <String, dynamic>{
                'sport': selectedPreset['sport'],
                'target_code': selectedPreset['code'],
                'target_name': selectedPreset['name'],
                'required_count': selectedPreset['req'],
                'set_primary': setAsPrimary,
              });
            },
            child: const Text('Add Goal Path'),
          ),
        ],
      ),
    ),
  );
}