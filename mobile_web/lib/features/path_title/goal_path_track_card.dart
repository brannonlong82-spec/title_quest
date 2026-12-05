import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import 'path_title_models.dart';

import '../../core/widgets/k9_tactile_button.dart';
class GoalPathTrackCard extends StatelessWidget {
  final dynamic dog;
  final List<ShowHistoryItem> history;
  final JsonObj goal;
  final VoidCallback onOpenBragCard;
  final ValueChanged<ReqNode> onTapFinishedNode;
  final VoidCallback onFindEvent;

  const GoalPathTrackCard({
    super.key,
    required this.dog,
    required this.history,
    required this.goal,
    required this.onOpenBragCard,
    required this.onTapFinishedNode,
    required this.onFindEvent,
  });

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
    final String code = (goal['target_code'] ?? dog.targetCode ?? 'CH').toString().toUpperCase();
    final String name = (goal['target_name'] ?? dog.targetName ?? code).toString();
    final String sport = (goal['sport'] ?? dog.activeSport ?? 'conformation').toString().toUpperCase();
    final List<ReqNode> reqNodes = buildNodesForGoal(dog, history, goal);
    final bool allFinished = reqNodes.isNotEmpty && reqNodes.every((ReqNode n) => n.isFinished);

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
                K9TactileButton(
  label: 'Brag Card',
  icon: Icons.auto_awesome,
  variant: K9TactileVariant.gold,
  compact: true,
  onPressed: onOpenBragCard,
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
                    for (final ReqNode node in reqNodes) ...[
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
                              onTap: node.isFinished ? () => onTapFinishedNode(node) : onFindEvent,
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
                              onPressed: node.isFinished ? () => onTapFinishedNode(node) : onFindEvent,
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
}