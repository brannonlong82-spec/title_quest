import 'package:flutter/material.dart';

class ShowHistoryItem {
  final String eventName;
  final String dateLabel;
  final String className;
  final String resultBadge;
  final String judgeName;
  final bool isMajorOrQ;
  final String notes;

  ShowHistoryItem({
    required this.eventName,
    required this.dateLabel,
    required this.className,
    required this.resultBadge,
    required this.judgeName,
    required this.isMajorOrQ,
    this.notes = '',
  });
}

class PathToTitleView extends StatefulWidget {
  final List<dynamic> dogs;
  final int selectedDogIdx;
  final ValueChanged<int> onSelectDog;
  final Map<String, dynamic>? roadmap;
  final bool loadingRoadmap;
  final Map<String, List<ShowHistoryItem>> historyByDogId;
  final VoidCallback onOpenQuickLog;

  const PathToTitleView({
    super.key,
    required this.dogs,
    required this.selectedDogIdx,
    required this.onSelectDog,
    required this.roadmap,
    required this.loadingRoadmap,
    required this.historyByDogId,
    required this.onOpenQuickLog,
  });

  @override
  State<PathToTitleView> createState() => _PathToTitleViewState();
}

class _PathToTitleViewState extends State<PathToTitleView> {
  bool _hasCertificatePinned = true;
  bool _watermarkFreePro = false;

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
                // Shareable Brag Card Preview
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
                    boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 12, offset: Offset(0, 6))],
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
                          Text(
                            dog.socialHandle,
                            style: const TextStyle(color: Colors.white70, fontSize: 12, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        dog.callName.toUpperCase(),
                        style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w900, letterSpacing: 1.1),
                      ),
                      Text(
                        dog.registeredName,
                        style: const TextStyle(color: Colors.white70, fontSize: 13),
                      ),
                      const SizedBox(height: 18),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _bragStat(isConf ? '${dog.earned}/${dog.requiredCount}' : '${dog.earned}/${dog.requiredCount}', isConf ? 'POINTS' : 'LEGS'),
                            _bragStat(isConf ? '${dog.majorsEarned}/2' : '${dog.judges.length}', isConf ? 'MAJORS' : 'JUDGES'),
                            _bragStat('${dog.showsEntered}', 'SHOWS'),
                          ],
                        ),
                      ),
                      if (!_watermarkFreePro) ...[
                        const SizedBox(height: 14),
                        const Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            'Tracked with Title Quest',
                            style: TextStyle(color: Colors.white54, fontSize: 11, fontStyle: FontStyle.italic),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Remove Watermark (Silver / Gold Perk)', style: TextStyle(fontSize: 13)),
                  value: _watermarkFreePro,
                  onChanged: (v) => setDialogState(() => _watermarkFreePro = v),
                ),
                const SizedBox(height: 8),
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

  @override
  Widget build(BuildContext context) {
    final dog = widget.dogs[widget.selectedDogIdx];
    final isConf = dog.activeSport == 'conformation';
    final history = widget.historyByDogId[dog.id] ?? [];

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

        // Top Milestone & "The Grind" Header Card
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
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
                            '${dog.callName} → ${dog.targetName} (${dog.targetCode})',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                          const SizedBox(height: 2),
                          Text(dog.registeredName, style: const TextStyle(fontSize: 12, color: Colors.blueGrey)),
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
                const SizedBox(height: 14),
                LinearProgressIndicator(
                  value: (dog.earned / dog.requiredCount).clamp(0.0, 1.0),
                  minHeight: 10,
                  borderRadius: BorderRadius.circular(8),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _metricPill(isConf ? '${dog.earned}/${dog.requiredCount}' : '${dog.earned}/${dog.requiredCount}', isConf ? 'Points' : 'Legs'),
                    _metricPill(isConf ? '${dog.majorsEarned}/2' : '${dog.judges.length}/2', isConf ? 'Majors' : 'Judges'),
                    _metricPill('${dog.showsEntered}', 'Shows Entered'),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Official AKC Title Certificate Slot
        Card(
          child: ListTile(
            leading: Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.amber.shade100,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.amber.shade700),
              ),
              child: Icon(Icons.verified, color: Colors.amber.shade900),
            ),
            title: Text(
              _hasCertificatePinned ? 'AKC Prerequisite Certificate Verified' : 'Pin Official AKC Certificate',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
            ),
            subtitle: Text(
              _hasCertificatePinned
                  ? 'Scanned via OCR • Tap to view or replace certificate PDF/photo'
                  : 'Upload certificate when it arrives in the mail (2–6 weeks)',
              style: const TextStyle(fontSize: 12),
            ),
            trailing: IconButton(
              icon: const Icon(Icons.document_scanner_outlined),
              onPressed: () {
                setState(() => _hasCertificatePinned = !_hasCertificatePinned);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Certificate slot updated!')),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Pre-Programmed AKC Prerequisite Roadmap
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('AKC Prerequisite Roadmap', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                const SizedBox(height: 8),
                if (widget.loadingRoadmap)
                  const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()))
                else if (widget.roadmap != null && widget.roadmap!['steps'] != null)
                  ...(widget.roadmap!['steps'] as List<dynamic>).asMap().entries.map((entry) {
                    final idx = entry.key;
                    final step = entry.value as Map<String, dynamic>;
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      leading: CircleAvatar(
                        radius: 15,
                        backgroundColor: const Color(0xFF1E3A8A),
                        child: Text('${idx + 1}', style: const TextStyle(color: Colors.white, fontSize: 12)),
                      ),
                      title: Text('${step['code']} — ${step['name']}', style: const TextStyle(fontWeight: FontWeight.bold)),
                      subtitle: Text('Rules: ${step['requirements']}'),
                    );
                  })
                else
                  const Text('Connect Go API to load live AKC prerequisite steps.'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        // Chronological Show & Photo Timeline
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('Show & Trial Timeline', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            TextButton.icon(
              onPressed: widget.onOpenQuickLog,
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add Show'),
            ),
          ],
        ),
        if (history.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Text('No shows logged yet for this dog. Tap + Log to record a result!'),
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

  Widget _metricPill(String val, String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF6FF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(val, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF1E3A8A))),
          Text(label, style: const TextStyle(fontSize: 11, color: Colors.blueGrey, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}