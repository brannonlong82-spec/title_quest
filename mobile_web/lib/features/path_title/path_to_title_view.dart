import 'package:flutter/material.dart';
import '../../core/api_client.dart';

class ShowHistoryItem {
  final String id;
  final String eventName;
  final String dateLabel;
  final String className;
  final String resultBadge;
  final String judgeName;
  final bool isMajorOrQ;
  final String notes;

  ShowHistoryItem({
    this.id = '',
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
  final bool isFinished;
  final ShowHistoryItem? linkedEvent;

  _ReqNode({
    required this.label,
    required this.isFinished,
    this.linkedEvent,
  });
}

class PathToTitleView extends StatefulWidget {
  final TitleQuestApi? api;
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
    final res = await showAddGoalPathDialog(context, dog.callName.toString());
    if (res == null) return;
    final dogId = dog.id.toString();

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
    final goalSport = (activeGoal['sport'] ?? dog.activeSport).toString().toLowerCase();
    final goalReq = (activeGoal['required_count'] as int?) ?? (dog.requiredCount as int);
    final sameAsPrimary = (activeGoal['target_code'] ?? '').toString().toUpperCase() == dog.targetCode.toString().toUpperCase();
    final earnedForGoal = sameAsPrimary ? (dog.earned as int) : 0;
    final majorsForGoal = sameAsPrimary ? (dog.majorsEarned as int) : 0;
    final isConf = goalSport == 'conformation';

    if (isConf) {
      return [
        _ReqNode(
          label: 'Major 1',
          isFinished: majorsForGoal >= 1,
          linkedEvent: history.isNotEmpty ? history.first : null,
        ),
        _ReqNode(
          label: 'Major 2',
          isFinished: majorsForGoal >= 2,
          linkedEvent: history.length > 1 ? history[1] : null,
        ),
        _ReqNode(
          label: '$goalReq Points',
          isFinished: earnedForGoal >= goalReq,
          linkedEvent: history.isNotEmpty ? history.first : null,
        ),
        _ReqNode(
          label: '3 Judges',
          isFinished: sameAsPrimary && dog.judges.length >= 3,
          linkedEvent: history.isNotEmpty ? history.first : null,
        ),
      ];
    }

    final total = goalReq.clamp(1, 5);
    return List.generate(total, (i) {
      final finished = i < earnedForGoal;
      return _ReqNode(
        label: 'Req ${i + 1}',
        isFinished: finished,
        linkedEvent: finished && i < history.length
            ? history[i]
            : (finished && history.isNotEmpty ? history.first : null),
      );
    });
  }

  void _showEventDetailsDialog(dynamic dog, _ReqNode node) {
    final ev = node.linkedEvent;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.verified, color: Colors.green),
            const SizedBox(width: 8),
            Expanded(child: Text('${dog.callName} • ${node.label}', style: const TextStyle(fontSize: 17))),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(ev?.eventName ?? 'Verified AKC Event', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
            const SizedBox(height: 6),
            Text('Date: ${ev?.dateLabel ?? "Completed"}'),
            Text('Class: ${ev?.className ?? dog.activeSport.toUpperCase()}'),
            Text('Judge: ${ev?.judgeName ?? (dog.judges.isNotEmpty ? dog.judges.first : "AKC Judge")}'),
            const SizedBox(height: 10),
            Chip(
              backgroundColor: Colors.amber.shade200,
              label: Text(ev?.resultBadge ?? 'Requirement Met', style: const TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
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
      width: 44,
      height: 4,
      margin: const EdgeInsets.only(top: 46),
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

            // Multi-Goal Paths Bar (+ Add Goal Path)
            MultiGoalSelectorBar(
              goals: dogGoals,
              activeTargetCode: activeCode,
              onSelectGoal: (g) => setState(() => _activeGoalByDogId[dogId] = g),
              onAddGoalPressed: () => _handleAddGoal(dog),
              onDeleteGoal: (goalId) => _handleDeleteGoal(dog, goalId),
            ),

            // Horizontal Path to Title Node Track (Dog -> Req 1 -> Req 2 -> Req 3 -> Goal)
            Card(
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
                        FilledButton.icon(
                          onPressed: () => _showTitleBragModal(dog, activeCode),
                          icon: const Icon(Icons.auto_awesome, size: 16),
                          label: const Text('Brag Card'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // START NODE: DOG
                            SizedBox(
                              width: 90,
                              child: Column(
                                children: [
                                  Text(dog.callName.toString(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                                  const SizedBox(height: 8),
                                  CircleAvatar(
                                    radius: 22,
                                    backgroundColor: const Color(0xFF1E3A8A),
                                    child: Text(
                                      dog.callName.toString()[0].toUpperCase(),
                                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  const Text('Start', style: TextStyle(fontSize: 11, color: Colors.blueGrey)),
                                ],
                              ),
                            ),

                            // REQUIREMENT NODES
                            for (final node in reqNodes) ...[
                              _buildConnector(node.isFinished),
                              SizedBox(
                                width: 128,
                                child: Column(
                                  children: [
                                    Text(
                                      node.label,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13),
                                    ),
                                    const SizedBox(height: 8),
                                    InkWell(
                                      borderRadius: BorderRadius.circular(24),
                                      onTap: node.isFinished
                                          ? () => _showEventDetailsDialog(dog, node)
                                          : widget.onFindEvent,
                                      child: Container(
                                        width: 44,
                                        height: 44,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: node.isFinished ? const Color(0xFF16A34A) : Colors.white,
                                          border: Border.all(
                                            color: node.isFinished ? const Color(0xFF16A34A) : const Color(0xFF0F172A),
                                            width: 3,
                                          ),
                                        ),
                                        child: Icon(
                                          node.isFinished ? Icons.check : Icons.search,
                                          color: node.isFinished ? Colors.white : const Color(0xFF475569),
                                          size: 20,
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
                              width: 96,
                              child: Column(
                                children: [
                                  Text('Goal: $activeCode', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
                                  const SizedBox(height: 8),
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: allFinished ? Colors.amber.shade400 : Colors.amber.shade50,
                                      border: Border.all(color: Colors.amber.shade800, width: 3),
                                    ),
                                    child: Icon(Icons.emoji_events, color: Colors.amber.shade900, size: 22),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    activeName,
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

            // Chronological Show & Trial Timeline
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Logged Events & Certificates', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                TextButton.icon(
                  onPressed: widget.onOpenQuickLog,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Log Show'),
                ),
              ],
            ),
            if (history.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('No shows logged yet for this dog. Tap + Log Show to record a result!'),
                ),
              )
            else
              ...history.map(
                (item) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: item.isMajorOrQ ? Colors.green.shade100 : Colors.blueGrey.shade100,
                      child: Icon(
                        item.isMajorOrQ ? Icons.emoji_events : Icons.pets,
                        color: item.isMajorOrQ ? Colors.green.shade800 : Colors.blueGrey.shade700,
                        size: 20,
                      ),
                    ),
                    title: Text(item.eventName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    subtitle: Text('${item.dateLabel} • ${item.className} • Judge ${item.judgeName}'),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Chip(
                          backgroundColor: item.isMajorOrQ ? Colors.amber.shade200 : Colors.grey.shade200,
                          label: Text(item.resultBadge, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                        ),
                        if (widget.onDeleteLog != null && item.id.isNotEmpty)
                          IconButton(
                            tooltip: 'Delete log',
                            icon: Icon(Icons.delete_outline, size: 18, color: Colors.red.shade400),
                            onPressed: () async {
                              final ok = await showDialog<bool>(
                                context: context,
                                builder: (ctx) => AlertDialog(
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
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class MultiGoalSelectorBar extends StatelessWidget {
  final List<Map<String, dynamic>> goals;
  final String activeTargetCode;
  final ValueChanged<Map<String, dynamic>> onSelectGoal;
  final VoidCallback onAddGoalPressed;
  final ValueChanged<String>? onDeleteGoal;

  const MultiGoalSelectorBar({
    super.key,
    required this.goals,
    required this.activeTargetCode,
    required this.onSelectGoal,
    required this.onAddGoalPressed,
    this.onDeleteGoal,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
              const Text(
                'Active Title Goal Paths',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF475569)),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                ),
                onPressed: onAddGoalPressed,
                icon: const Icon(Icons.add_circle_outline, size: 16),
                label: const Text('Add Goal Path', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: goals.map((Map<String, dynamic> g) {
              final code = (g['target_code'] ?? '').toString();
              final name = (g['target_name'] ?? code).toString();
              final sport = (g['sport'] ?? '').toString().toUpperCase();
              final goalId = (g['id'] ?? '').toString();
              final selected = code.toUpperCase() == activeTargetCode.toUpperCase();

              return InputChip(
                selected: selected,
                selectedColor: const Color(0xFFDBEAFE),
                avatar: Icon(
                  selected ? Icons.flag : Icons.flag_outlined,
                  size: 16,
                  color: selected ? const Color(0xFF1E3A8A) : Colors.blueGrey,
                ),
                label: Text(
                  '$code • $name ($sport)',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: selected ? const Color(0xFF1E3A8A) : const Color(0xFF1E293B),
                  ),
                ),
                onPressed: () => onSelectGoal(g),
                onDeleted: (goals.length > 1 && goalId.isNotEmpty && onDeleteGoal != null)
                    ? () => onDeleteGoal!(goalId)
                    : null,
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

Future<Map<String, dynamic>?> showAddGoalPathDialog(BuildContext context, String dogName) {
  const List<Map<String, dynamic>> presets = <Map<String, dynamic>>[
    {'sport': 'conformation', 'code': 'CH', 'name': 'Champion', 'req': 15},
    {'sport': 'conformation', 'code': 'GCH', 'name': 'Grand Champion', 'req': 25},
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
    {'sport': 'fast_cat', 'code': 'FCAT', 'name': 'FCAT (1000 Pts)', 'req': 1000},
    {'sport': 'therapy', 'code': 'THD', 'name': 'Therapy Dog', 'req': 50},
  ];

  Map<String, dynamic> selectedPreset = presets.first;
  bool setAsPrimary = true;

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
              onChanged: (bool? v) => setDialogState(() => setAsPrimary = v ?? true),
              title: const Text('Set as active focus on My Team card', style: TextStyle(fontSize: 13)),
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