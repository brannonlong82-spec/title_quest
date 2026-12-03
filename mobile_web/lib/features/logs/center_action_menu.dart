import 'package:flutter/material.dart';

class CenterActionMenu extends StatelessWidget {
  final String currentTier;
  final VoidCallback onQuickLog;
  final VoidCallback onScanOcr;
  final VoidCallback onAddDog;
  final VoidCallback onOpenSubscription;

  const CenterActionMenu({
    super.key,
    required this.currentTier,
    required this.onQuickLog,
    required this.onScanOcr,
    required this.onAddDog,
    required this.onOpenSubscription,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Ringside Quick Actions', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          ListTile(
            leading: const CircleAvatar(
              backgroundColor: Color(0xFF1E3A8A),
              child: Icon(Icons.edit_note, color: Colors.white),
            ),
            title: const Text('Log a Show / Run Result', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('15-second ringside score, point & judge logger'),
            onTap: () {
              Navigator.pop(context);
              onQuickLog();
            },
          ),
          ListTile(
            leading: CircleAvatar(
              backgroundColor: Colors.amber.shade700,
              child: const Icon(Icons.document_scanner, color: Colors.white),
            ),
            title: const Text('Scan or Import AKC File (PDF / Photo)', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('Auto-build dog profiles or extract show results'),
            onTap: () {
              Navigator.pop(context);
              onScanOcr();
            },
          ),
          ListTile(
            leading: const CircleAvatar(
              backgroundColor: Colors.teal,
              child: Icon(Icons.pets, color: Colors.white),
            ),
            title: const Text('Add a New Dog', style: TextStyle(fontWeight: FontWeight.bold)),
            subtitle: const Text('Create a dog profile & title goal in Supabase'),
            onTap: () {
              Navigator.pop(context);
              onAddDog();
            },
          ),
          ListTile(
            leading: const CircleAvatar(
              backgroundColor: Colors.indigo,
              child: Icon(Icons.workspace_premium, color: Colors.white),
            ),
            title: Text(
              'Subscription Plan (${currentTier.toUpperCase()})',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: const Text('Switch between Free, Silver & Gold membership'),
            onTap: () {
              Navigator.pop(context);
              onOpenSubscription();
            },
          ),
        ],
      ),
    );
  }
}