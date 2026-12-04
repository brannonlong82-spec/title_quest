import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import 'show_event_album_dialog.dart';
import '../../models/dog_profile.dart';

class ShowHistoryItem {
  final String id;
  final String sport;
  final String eventName;
  final String dateLabel;
  final String className;
  final String resultBadge;
  final String judgeName;
  final bool isMajorOrQ;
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
  final VoidCallback onFindEvent;

  const PathToTitleView({
    super.key,
    this.api,
    this.currentTier = 'beta',
    this.onOpenSubscription,
    required this.dogs,
    required this.selectedDogIdx,
    required this.onSelectDog,
    required this.roadmap,
    required this.loadingRoadmap,
    required this.historyByDogId,
    required this.onOpenQuickLog,
    this.onDeleteLog,
    required this.onFindEvent,
  });

  @override
  State<PathToTitleView> createState() => _PathToTitleViewState();
}

class _PathToTitleViewState extends State<PathToTitleView> {
  bool _watermarkFreePro = false;
  final Map<String, Map<String, int>> _albumCountsByDogId = {};
  final Map<String, List<Map<String, dynamic>>> _goalsByDogId = {};
  final Map<String, Map<String, dynamic>> _activeGoalByDogId = {};
  String _loadedDogId = '';

  @override
  void initState() {
    super.initState();
    _ensureGoalsLoaded();
  }

  @override
  void didUpdateWidget(covariant PathToTitleView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _ensureGoalsLoaded();
  }

  Map<String, dynamic> _defaultGoalForDog(dynamic dog) {
    return <String, dynamic>{
      'id': '',
      'dog_id': dog.id.toString(),
      'sport': dog.activeSport.toString(),
      'target_code': dog.targetCode.toString(),
      'target_name': dog.targetName.toString(),
      'required_count': dog.requiredCount as int,
    };
  }

  Future<void> _ensureGoalsLoaded() async {
    if (widget.dogs.isEmpty) return;
    final idx = widget.selectedDogIdx.clamp(0, widget.dogs.length - 1);
    final dog = widget.dogs[idx];
    final dogId = dog.id.toString();
    if (!_albumCountsByDogId.containsKey(dogId)) { _refreshAlbumCounts(dogId); }
    if (_loadedDogId == dogId && _goalsByDogId.containsKey(dogId)) return;
    _loadedDogId = dogId;

    if (widget.api == null) {
      setState(() {
        _goalsByDogId[dogId] = [_defaultGoalForDog(dog)];
        _activeGoalByDogId.putIfAbsent(dogId, () => _defaultGoalForDog(dog));
      });
      return;
    }

    try {
      final fetched = await widget.api!.fetchDogGoals(dogId);
      if (!mounted) return;
      setState(() {
        final list = fetched.isNotEmpty ? fetched : [_defaultGoalForDog(dog)];
        _goalsByDogId[dogId] = list;
        _activeGoalByDogId.putIfAbsent(dogId, () => list.first);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _goalsByDogId.putIfAbsent(dogId, () => [_defaultGoalForDog(dog)]);
        _activeGoalByDogId.putIfAbsent(dogId, () => _defaultGoalForDog(dog));
      });
    }
  }

  Future<void> _handleAddGoal(dynamic dog) async {
    final dogId = dog.id.toString();
    final currentGoals = _goalsByDogId[dogId] ?? [_defaultGoalForDog(dog)];
    final maxGoals = maxGoalsPerDogForSubscriptionTier(widget.currentTier);

    if (currentGoals.length >= maxGoals) {
      await showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Active Title Goal Limit Reached'),
          content: Text(
            'Your ${widget.currentTier.toUpperCase()} plan supports $maxGoals active title goal(s) per dog.\n\n'
            '• Basic (\$9.99/yr): 1 active goal per dog\n'
            '• Silver (\$49.99/yr): Up to 3 active goals per dog\n'
            '• Gold (\$79.99/yr): Unlimited active goals per dog',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            if (widget.onOpenSubscription != null)
              FilledButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  widget.onOpenSubscription!();
                },
                child: const Text('Upgrade Plan'),
              ),
          ],
        ),
      );
      return;
    }

    final res = await showAddGoalPathDialog(context, dog.callName.toString());
    if (res == null) return;

    Map<String, dynamic> savedGoal = <String, dynamic>{
      'id': 'local-${DateTime.now().millisecondsSinceEpoch}',
      'dog_id': dogId,
      'sport': res['sport'],
      'target_code': res['target_code'],
      'target_name': res['target_name'],
      'required_count': res['required_count'],
    };

    if (widget.api != null) {
      try {
        savedGoal = await widget.api!.addDogGoal(dogId, res);
      } catch (_) {}
    }

    if (!mounted) return;
    setState(() {
      final existing = List<Map<String, dynamic>>.from(
        _goalsByDogId[dogId] ?? [_defaultGoalForDog(dog)],
      );
      existing.removeWhere(
        (g) => (g['target_code'] ?? '').toString().toUpperCase() == (savedGoal['target_code'] ?? '').toString().toUpperCase(),
      );
      existing.add(savedGoal);
      _goalsByDogId[dogId] = existing;
      _activeGoalByDogId[dogId] = savedGoal;
    });
  }

  Future<void> _handleDeleteGoal(dynamic dog, String goalId) async {
    final dogId = dog.id.toString();
    if (widget.api != null && !goalId.startsWith('local-')) {
      try {
        await widget.api!.deleteDogGoal(dogId, goalId);
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      final existing = List<Map<String, dynamic>>.from(_goalsByDogId[dogId] ?? []);
      existing.removeWhere((g) => (g['id'] ?? '').toString() == goalId);
      if (existing.isEmpty) existing.add(_defaultGoalForDog(dog));
      _goalsByDogId[dogId] = existing;
      _activeGoalByDogId[dogId] = existing.first;
    });
  }

  List<_ReqNode> _buildRequirementNodes(
    dynamic dog,
    List<ShowHistoryItem> history,
    Map<String, dynamic> activeGoal,
  ) {
    final String dogSport = (dog.activeSport ?? 'conformation').toString().toLowerCase();
    String sport = dogSport;
    String targetCode = (dog.targetCode ?? 'CH').toString().toUpperCase();
    int reqCount = (dog.requiredCount is int) ? (dog.requiredCount as int) : 15;

    final bool sameSportAsDog = sport == dogSport;

    int earned = sameSportAsDog && (dog.earned is int) ? (dog.earned as int) : 0;
    int majorsEarned = sameSportAsDog && (dog.majorsEarned is int) ? (dog.majorsEarned as int) : 0;

    final Set<String> uniqueJudges = <String>{};
    if (sameSportAsDog && dog.judges is Iterable) {
      for (final dynamic j in (dog.judges as Iterable)) {
        final String clean = j.toString().trim().toLowerCase();
        if (clean.isNotEmpty) {
          uniqueJudges.add(clean);
        }
      }
    }

    int parsedHistoryPts = 0;
    int parsedHistoryQs = 0;
    final RegExp ptRegex = RegExp(r'(\d+)\s*-?\s*Pt', caseSensitive: false);

    final List<ShowHistoryItem> sportHistory = history
        .where((ShowHistoryItem h) => h.sport.isEmpty || h.sport.toLowerCase() == sport)
        .toList();

    for (final ShowHistoryItem h in sportHistory) {
      final String j = h.judgeName.trim().toLowerCase();
      if (j.isNotEmpty && (sport == 'conformation' || h.isMajorOrQ)) {
        uniqueJudges.add(j);
      }
      final RegExpMatch? m = ptRegex.firstMatch(h.resultBadge);
      if (m != null) {
        parsedHistoryPts += int.tryParse(m.group(1) ?? '0') ?? 0;
      }
      if (h.isMajorOrQ) {
        parsedHistoryQs++;
      }
    }

    if (sport == 'conformation' && parsedHistoryPts > earned) {
      earned = parsedHistoryPts;
    } else if (sport != 'conformation' && !sameSportAsDog) {
      earned = parsedHistoryQs;
    }

    final int judgesCount = uniqueJudges.length;
    final ShowHistoryItem? latestEvent = sportHistory.isNotEmpty ? sportHistory.first : null;

    if (sport == 'conformation') {
      final int ptsReq = reqCount > 0 ? reqCount : (targetCode == 'GCH' ? 25 : 15);
      final int majorsReq = targetCode == 'GCH' ? 3 : 2;
      const int judgesReq = 3;

      // Chronological list of completed Major events (oldest first -> Major 1, Major 2, ...)
      final List<ShowHistoryItem> majorEvents = sportHistory
          .where((ShowHistoryItem h) =>
              h.isMajorOrQ || h.resultBadge.toUpperCase().contains('MAJOR'))
          .toList()
          .reversed
          .toList();

      if (majorEvents.length > majorsEarned) {
        majorsEarned = majorEvents.length;
      }

      final List<_ReqNode> nodes = <_ReqNode>[];
      for (int i = 0; i < majorsReq; i++) {
        final bool majorDone = i < majorEvents.length || i < majorsEarned;
        final ShowHistoryItem? ev = i < majorEvents.length
            ? majorEvents[i]
            : (majorDone ? latestEvent : null);
        final String majorLabel =
            (majorDone && ev != null && ev.eventName.trim().isNotEmpty)
                ? ev.eventName.trim()
                : 'Major ${i + 1}';

        nodes.add(
          _ReqNode(
            label: majorLabel,
            badgeText: '',
            isFinished: majorDone,
            linkedEvent: ev,
          ),
        );
      }

      nodes.add(
        _ReqNode(
          label: '$earned/$ptsReq Points',
          badgeText: '$earned/$ptsReq',
          isFinished: earned >= ptsReq,
          linkedEvent: latestEvent,
        ),
      );

      nodes.add(
        _ReqNode(
          label: '$judgesCount/$judgesReq Judges',
          badgeText: '$judgesCount/$judgesReq',
          isFinished: judgesCount >= judgesReq,
          linkedEvent: latestEvent,
        ),
      );

      return nodes;
    }

    if (sport == 'fast_cat') {
      final int ptsReq = reqCount > 0 ? reqCount : 150;
      return <_ReqNode>[
        _ReqNode(
          label: '$earned/$ptsReq Points',
          badgeText: '$earned/$ptsReq',
          isFinished: earned >= ptsReq,
          linkedEvent: latestEvent,
        ),
      ];
    }

    if (sport == 'therapy') {
      final int visitsReq = reqCount > 0 ? reqCount : 50;
      return <_ReqNode>[
        _ReqNode(
          label: '$earned/$visitsReq Visits',
          badgeText: '$earned/$visitsReq',
          isFinished: earned >= visitsReq,
          linkedEvent: latestEvent,
        ),
      ];
    }

    final int legsReq = reqCount > 0 ? reqCount : 3;
    final int judgesReq = (sport == 'obedience' ||
            targetCode == 'RACH' ||
            targetCode == 'MACH' ||
            targetCode == 'OTCH')
        ? 3
        : 2;

    final List<ShowHistoryItem> qEvents = sportHistory
        .where((ShowHistoryItem h) => h.isMajorOrQ)
        .toList()
        .reversed
        .toList();

    final List<_ReqNode> perfNodes = <_ReqNode>[];
    if (legsReq <= 5) {
      for (int i = 0; i < legsReq; i++) {
        final bool legDone = i < qEvents.length || i < earned;
        final ShowHistoryItem? ev = i < qEvents.length
            ? qEvents[i]
            : (legDone ? latestEvent : null);
        final String legLabel =
            (legDone && ev != null && ev.eventName.trim().isNotEmpty)
                ? ev.eventName.trim()
                : 'Leg ${i + 1}';

        perfNodes.add(
          _ReqNode(
            label: legLabel,
            badgeText: '',
            isFinished: legDone,
            linkedEvent: ev,
          ),
        );
      }
    } else {
      perfNodes.add(
        _ReqNode(
          label: '$earned/$legsReq Qs',
          badgeText: '$earned/$legsReq',
          isFinished: earned >= legsReq,
          linkedEvent: latestEvent,
        ),
      );
    }

    perfNodes.add(
      _ReqNode(
        label: '$judgesCount/$judgesReq Judges',
        badgeText: '$judgesCount/$judgesReq',
        isFinished: judgesCount >= judgesReq,
        linkedEvent: latestEvent,
      ),
    );

    return perfNodes;
  }

  String _logKeyForEvent(ShowHistoryItem? ev, String fallbackTitle) {
    if (ev != null && ev.id.isNotEmpty) return ev.id;
    final String name = (ev?.eventName ?? fallbackTitle).trim();
    final String date = (ev?.dateLabel ?? 'Completed').trim();
    return '${name}_$date'.replaceAll(RegExp(r'\s+'), '_');
  }

  Future<void> _refreshAlbumCounts(String dogId) async {
    final TitleQuestApi? api = widget.api;
    if (api == null || dogId.isEmpty) return;
    try {
      final List<JsonObj> allItems = await api.fetchShowAlbum(dogId);
      final Map<String, int> counts = <String, int>{};
      for (final JsonObj it in allItems) {
        final String k = (it['log_key'] ?? '').toString();
        if (k.isNotEmpty) {
          counts[k] = (counts[k] ?? 0) + 1;
        }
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
        nodeTitle: item.eventName,
        eventName: item.eventName,
        dateLabel: item.dateLabel,
        className: item.className,
        judgeName: item.judgeName.isNotEmpty ? item.judgeName : 'AKC Judge',
        resultBadge: item.resultBadge,
        notes: item.notes,
        isMajorOrQ: item.isMajorOrQ,
        logKey: logKey,
      ),
    );
    await _refreshAlbumCounts(dogId);
  }

  Future<void> _showEventDetailsDialog(dynamic dog, _ReqNode node) async {
    final ShowHistoryItem? ev = node.linkedEvent;
    if (ev != null) {
      await _openHistoryEventCard(dog, ev);
      return;
    }
    final String dogId = (dog.id ?? '').toString();
    final String eventName = 'Verified AKC Event';
    final String logKey = _logKeyForEvent(null, node.label);

    await showDialog<void>(
      context: context,
      builder: (_) => ShowEventAlbumDialog(
        api: widget.api,
        dogId: dogId,
        dogCallName: (dog.callName ?? 'Dog').toString(),
        nodeTitle: node.label,
        eventName: eventName,
        dateLabel: 'Completed',
        className: dog.activeSport.toString().toUpperCase(),
        judgeName: (dog.judges is Iterable && (dog.judges as Iterable).isNotEmpty)
            ? (dog.judges as Iterable).first.toString()
            : 'AKC Judge',
        resultBadge: 'Requirement Met',
        isMajorOrQ: node.isFinished,
        logKey: logKey,
      ),
    );
    await _refreshAlbumCounts(dogId);
  }

  void _showTitleBragModal(dynamic dog, String activeCode) {
    final isConf = dog.activeSport == 'conformation';
    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Title Brag Card', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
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
                            decoration: BoxDecoration(
                              color: Colors.amber.shade400,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(
                              'CHASE TO $activeCode',
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 11, color: Colors.black),
                            ),
                          ),
                          Text(dog.socialHandle.toString(), style: const TextStyle(color: Colors.white70, fontSize: 12)),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        dog.callName.toString().toUpperCase(),
                        style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900),
                      ),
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
                            _bragStat('${dog.earned}/${dog.requiredCount}', isConf ? 'POINTS' : 'LEGS'),
                            _bragStat(isConf ? '${dog.majorsEarned}/2' : '${dog.judges.length}', isConf ? 'MAJORS' : 'JUDGES'),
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
                  onChanged: (v) => setDialogState(() => _watermarkFreePro = v),
                ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('Brag Card for ${dog.callName} ready to share!')),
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

  @override
  Widget build(BuildContext context) {
    if (widget.dogs.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('Add a dog on My Team to track Title Goal Paths.'),
        ),
      );
    }

    final safeIdx = widget.selectedDogIdx.clamp(0, widget.dogs.length - 1);
    final dog = widget.dogs[safeIdx];
    final dogId = dog.id.toString();
    final dogGoals = _goalsByDogId[dogId] ?? [_defaultGoalForDog(dog)];
    final activeGoal = _activeGoalByDogId[dogId] ?? dogGoals.first;
    final activeCode = (activeGoal['target_code'] ?? dog.targetCode).toString();
    final activeName = (activeGoal['target_name'] ?? dog.targetName).toString();
    final history = widget.historyByDogId[dog.id] ?? [];
    final reqNodes = _buildRequirementNodes(dog, history, activeGoal);
    final allFinished = reqNodes.every((n) => n.isFinished);
    final maxGoals = maxGoalsPerDogForSubscriptionTier(widget.currentTier);
    final maxLabel = maxGoals >= 9999 ? '∞' : '$maxGoals';

    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 880),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
          children: [
            // Dog Selector Strip
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: List.generate(widget.dogs.length, (i) {
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text('${widget.dogs[i].callName} (${widget.dogs[i].targetCode})'),
                      selected: safeIdx == i,
                      onSelected: (_) => widget.onSelectDog(i),
                    ),
                  );
                }),
              ),
            ),
            const SizedBox(height: 12),

            // Horizontal Path to Title Card with Built-In Multi-Goal Switcher & "+ Add Goal" Button
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${dog.callName} — Path to $activeCode',
                                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                              ),
                              Text(
                                '${dog.registeredName} • ${dog.showsEntered} Shows Entered',
                                style: const TextStyle(fontSize: 12, color: Colors.blueGrey),
                              ),
                            ],
                          ),
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: () => _handleAddGoal(dog),
                              icon: const Icon(Icons.add_circle_outline, size: 16),
                              label: const Text('Add Goal'),
                            ),
                            FilledButton.icon(
                              onPressed: () => _showTitleBragModal(dog, activeCode),
                              icon: const Icon(Icons.auto_awesome, size: 16),
                              label: const Text('Brag Card'),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Embedded Active Goal Paths Strip right inside the card
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
                      ),
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Text(
                            'Active Goals (${dogGoals.length}/$maxLabel):',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF475569)),
                          ),
                          ...dogGoals.map((Map<String, dynamic> g) {
                            final code = (g['target_code'] ?? '').toString();
                            final name = (g['target_name'] ?? code).toString();
                            final sport = (g['sport'] ?? '').toString().toUpperCase();
                            final goalId = (g['id'] ?? '').toString();
                            final selected = code.toUpperCase() == activeCode.toUpperCase();

                            return InputChip(
                              visualDensity: VisualDensity.compact,
                              selected: selected,
                              selectedColor: const Color(0xFFDBEAFE),
                              avatar: Icon(
                                selected ? Icons.flag : Icons.flag_outlined,
                                size: 15,
                                color: selected ? const Color(0xFF1E3A8A) : Colors.blueGrey,
                              ),
                              label: Text(
                                '$code • $name ($sport)',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                                ),
                              ),
                              onPressed: () => setState(() => _activeGoalByDogId[dogId] = g),
                              onDeleted: (dogGoals.length > 1 && goalId.isNotEmpty)
                                  ? () => _handleDeleteGoal(dog, goalId)
                                  : null,
                            );
                          }),
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),

                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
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
                                    'Goal: $activeCode',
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
                                activeName.toString(),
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
            ),
            const SizedBox(height: 12),

            // Chronological Show & Trial Timeline (Tappable for both Majors & Minors)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Logged Events & Certificates', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                    Text(
                      'Tap any major or minor show to review details, photos & certificates',
                      style: TextStyle(fontSize: 11, color: Colors.blueGrey),
                    ),
                  ],
                ),
                TextButton.icon(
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
                  child: Text('No shows logged yet for this dog. Tap + Log Show to record a result!'),
                ),
              )
            else
              ...history.map((ShowHistoryItem item) {
                final String dId = (dog.id ?? '').toString();
                final String itemKey = _logKeyForEvent(item, item.eventName);
                final int albumCount = _albumCountsByDogId[dId]?[itemKey] ?? 0;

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
                                Text(
                                  item.eventName,
                                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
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
                                      albumCount > 0 ? 'Album ($albumCount)' : 'Show Card',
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
                                          TextButton(
                                            onPressed: () => Navigator.pop(ctx, false),
                                            child: const Text('Cancel'),
                                          ),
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
        ),
      ),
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
    {'sport': 'agility', 'code': 'MACH', 'name': 'Master Agility Champion', 'req': 20},
    {'sport': 'rally', 'code': 'RN', 'name': 'Rally Novice', 'req': 3},
    {'sport': 'rally', 'code': 'RA', 'name': 'Rally Advanced', 'req': 3},
    {'sport': 'rally', 'code': 'RE', 'name': 'Rally Excellent', 'req': 3},
    {'sport': 'rally', 'code': 'RACH', 'name': 'Rally Champion', 'req': 20},
    {'sport': 'obedience', 'code': 'CD', 'name': 'Companion Dog', 'req': 3},
    {'sport': 'obedience', 'code': 'CDX', 'name': 'Companion Dog Excellent', 'req': 3},
    {'sport': 'obedience', 'code': 'UD', 'name': 'Utility Dog', 'req': 3},
    {'sport': 'scent_work', 'code': 'SCN', 'name': 'Scent Work Novice', 'req': 3},
    {'sport': 'scent_work', 'code': 'SCA', 'name': 'Scent Work Advanced', 'req': 3},
    {'sport': 'scent_work', 'code': 'SCE', 'name': 'Scent Work Excellent', 'req': 3},
    {'sport': 'fast_cat', 'code': 'BCAT', 'name': 'BCAT (150 Pts)', 'req': 150},
    {'sport': 'fast_cat', 'code': 'DCAT', 'name': 'DCAT (500 Pts)', 'req': 500},
    {'sport': 'fast_cat', 'code': 'FCAT', 'name': 'FCAT (1,000 Pts)', 'req': 1000},
    {'sport': 'therapy', 'code': 'THD', 'name': 'Therapy Dog', 'req': 50},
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
              decoration: const InputDecoration(
                labelText: 'Select AKC Title Goal',
                border: OutlineInputBorder(),
              ),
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
              title: const Text('Set as primary focus on My Team card', style: TextStyle(fontSize: 13)),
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