import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import 'path_title_models.dart';

Future<void> showTitleBragModal({
  required BuildContext context,
  required dynamic dog,
  required JsonObj goal,
  required bool initialWatermarkFree,
  required ValueChanged<bool> onWatermarkChanged,
}) {
  final String sport = (goal['sport'] ?? dog.activeSport ?? 'conformation').toString().toLowerCase();
  final String code = (goal['target_code'] ?? dog.targetCode ?? 'CH').toString().toUpperCase();
  final bool isConf = sport == 'conformation';
  final int req = (goal['required_count'] is num)
      ? (goal['required_count'] as num).toInt()
      : defaultRequiredForCode(sport, code);

  bool watermarkFree = initialWatermarkFree;

  return showDialog<void>(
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
                          child: Text(
                            'CHASE TO $code',
                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 11, color: Colors.black),
                          ),
                        ),
                        Text((dog.socialHandle ?? '').toString(), style: const TextStyle(color: Colors.white70, fontSize: 12)),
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
                          _BragStat(value: '${dog.earned}/$req', label: isConf ? 'POINTS' : 'LEGS/PTS'),
                          _BragStat(
                            value: isConf ? '${dog.majorsEarned}' : '${(dog.judges as List).length}',
                            label: isConf ? 'MAJORS' : 'JUDGES',
                          ),
                          _BragStat(value: '${dog.showsEntered}', label: 'SHOWS'),
                        ],
                      ),
                    ),
                    if (!watermarkFree) ...[
                      const SizedBox(height: 12),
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
              SwitchListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: const Text('Remove Watermark (Silver / Gold Perk)', style: TextStyle(fontSize: 13)),
                value: watermarkFree,
                onChanged: (bool v) {
                  setDialogState(() => watermarkFree = v);
                  onWatermarkChanged(v);
                },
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

class _BragStat extends StatelessWidget {
  final String value;
  final String label;

  const _BragStat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(value, style: const TextStyle(color: Colors.amberAccent, fontSize: 18, fontWeight: FontWeight.w900)),
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold)),
      ],
    );
  }
}