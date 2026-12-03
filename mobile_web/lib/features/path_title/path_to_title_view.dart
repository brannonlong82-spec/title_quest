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

  List<_ReqNode> _buildRequirementNodes(dynamic dog, List<ShowHistoryItem> history) {
    final isConf = dog.activeSport == 'conformation';
    if (isConf) {
      return [
        _ReqNode(
          label: 'Major 1',
          isFinished: dog.majorsEarned >= 1,
          linkedEvent: history.isNotEmpty ? history.first : null,
        ),
        _ReqNode(
          label: 'Major 2',
          isFinished: dog.majorsEarned >= 2,
          linkedEvent: history.length > 1 ? history[1] : null,
        ),
        _ReqNode(
          label: '${dog.requiredCount} Points',
          isFinished: dog.earned >= dog.requiredCount,
          linkedEvent: history.isNotEmpty ? history.first : null,
        ),
        _ReqNode(
          label: '3 Judges',
          isFinished: dog.judges.length >= 3,
          linkedEvent: history.isNotEmpty ? history.first : null,
        ),
      ];
    }

    final total = (dog.requiredCount as int).clamp(1, 5);
    return List.generate(total, (i) {
      final finished = i < (dog.earned as int);
      return _ReqNode(
        label: 'Req ${i + 1}',
        isFinished: finished,
        linkedEvent: finished && i < history.length ? history[i] : (finished && history.isNotEmpty ? history.first : null),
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

  void _showTitleBragModal(dynamic dog) {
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
                              'CHASE TO ${dog.targetCode}',
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 11, color: Colors.black),
                            ),
                          ),
                          Text(dog.socialHandle, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        dog.callName.toUpperCase(),
                        style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900),
                      ),
                      Text(dog.registeredName, style: const TextStyle(color: Colors.white70, fontSize: 13)),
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
    final dog = widget.dogs[widget.selectedDogIdx];
    final history = widget.historyByDogId[dog.id] ?? [];
    final reqNodes = _buildRequirementNodes(dog, history);
    final allFinished = reqNodes.every((n) => n.isFinished);

    return ListView(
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
                  selected: widget.selectedDogIdx == i,
                  onSelected: (_) => widget.onSelectDog(i),
                ),
              );
            }),
          ),
        ),
        const SizedBox(height: 12),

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
                            '${dog.callName} — Path to ${dog.targetCode}',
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
                      onPressed: () => _showTitleBragModal(dog),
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
                              Text(dog.callName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                              const SizedBox(height: 8),
                              CircleAvatar(
                                radius: 22,
                                backgroundColor: const Color(0xFF1E3A8A),
                                child: Text(
                                  dog.callName[0],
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
                              Text('Goal: ${dog.targetCode}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 13)),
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
                                dog.targetName,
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
          ...history.map((item) => Card(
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
                  trailing: Chip(
                    backgroundColor: item.isMajorOrQ ? Colors.amber.shade200 : Colors.grey.shade200,
                    label: Text(item.resultBadge, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 11)),
                  ),
                ),
              )),
      ],
    );
  }
}