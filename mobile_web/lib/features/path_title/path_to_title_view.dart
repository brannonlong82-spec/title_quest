import '../../core/utils/k9_haptics.dart';

import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../models/dog_profile.dart';
import 'goal_path_track_card.dart';
import 'goal_paths_bar.dart';
import 'logged_events_section.dart';
import 'path_title_models.dart';
import 'show_event_album_dialog.dart';
import 'title_brag_modal.dart';

import '../../core/widgets/k9_tactile_button.dart';
export 'goal_paths_bar.dart' show showAddGoalPathDialog;
export 'path_title_models.dart' show ShowHistoryItem;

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
    final String logKey = logKeyForEvent(item, item.eventName);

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

  Future<void> _showEventDetailsDialog(dynamic dog, ReqNode node) async {
    K9Haptics.tap();
    if (node.linkedEvent != null) {
      await _openHistoryEventCard(dog, node.linkedEvent!);
      return;
    }
    final String dogId = (dog.id ?? '').toString();
    final String logKey = logKeyForEvent(null, node.label);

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
    if (context.mounted) final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      await widget.api!.addDogGoal(dogId, chosen);
      await _syncCurrentDogData();
      if (widget.onRefreshRoster != null) {
        await widget.onRefreshRoster!();
      }
      setState(() => _goalFilterCode = '__ALL__');
      if (mounted) { ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Added ${chosen['target_code']} (${chosen['target_name']}) path for ${dog.callName}!')),
      ); }
    } catch (e) {
      if (mounted) { ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not add goal path: $e'))); }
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
              final String codesLabel = dGoals
                  .map((JsonObj g) => (g['target_code'] ?? '').toString())
                  .where((String s) => s.isNotEmpty)
                  .join(' • ');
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

        // 2. Multi-Goal Path Bar
        GoalPathsBar(
          allGoals: allGoals,
          capLabel: capLabel,
          goalFilterCode: _goalFilterCode,
          onSelectFilterCode: (String next) => setState(() => _goalFilterCode = next),
          onAddGoal: () => _handleAddGoal(dog, allGoals),
          onDeleteGoal: (String goalId) => _handleDeleteGoal(dog, goalId),
        ),

        // 3. Dedicated Horizontal Path Card for EACH Active Goal
        ...goalsToRender.map(
          (JsonObj g) => GoalPathTrackCard(
            dog: dog,
            history: history,
            goal: g,
            onOpenBragCard: () => showTitleBragModal(
              context: context,
              dog: dog,
              goal: g,
              initialWatermarkFree: _watermarkFreePro,
              onWatermarkChanged: (bool v) => setState(() => _watermarkFreePro = v),
            ),
            onTapFinishedNode: (ReqNode node) => _showEventDetailsDialog(dog, node),
            onFindEvent: widget.onFindEvent,
          ),
        ),

        const SizedBox(height: 6),

        // 4. Logged Events & Certificates
        LoggedEventsSection(
          history: history,
          albumCounts: _albumCountsByDogId[dogId] ?? const <String, int>{},
          onOpenQuickLog: widget.onOpenQuickLog,
          onOpenEventCard: (ShowHistoryItem item) => _openHistoryEventCard(dog, item),
          onDeleteLog: widget.onDeleteLog,
        ),
      ],
    );
  }
}