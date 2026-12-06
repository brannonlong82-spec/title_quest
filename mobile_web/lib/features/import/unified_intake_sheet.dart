import 'package:flutter/material.dart';

class UnifiedIntakeSheet extends StatelessWidget {
  final VoidCallback onPickFileOrScan;
  final VoidCallback onOpenRegistryImport;
  final VoidCallback onAddDogManually;
  final VoidCallback? onQuickLogRun;

  const UnifiedIntakeSheet({
    super.key,
    required this.onPickFileOrScan,
    required this.onOpenRegistryImport,
    required this.onAddDogManually,
    this.onQuickLogRun,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Add Dog, Scan or Import',
                  style: TextStyle(fontSize: 19, fontWeight: FontWeight.w900),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const Text(
              'Choose how you want to bring in records—no pre-filled sample data.',
              style: TextStyle(fontSize: 12, color: Colors.blueGrey),
            ),
            const SizedBox(height: 14),
            _IntakeOptionTile(
              icon: Icons.document_scanner_outlined,
              iconColor: const Color(0xFF065F46),
              bgColor: const Color(0xFFECFDF5),
              title: 'Scan or Import File (PDF / Photo / TXT)',
              subtitle: 'Camera, gallery, or document file with review & confirm',
              onTap: () {
                Navigator.pop(context);
                onPickFileOrScan();
              },
            ),
            const SizedBox(height: 10),
            _IntakeOptionTile(
              icon: Icons.cloud_download_outlined,
              iconColor: const Color(0xFF1E3A8A),
              bgColor: const Color(0xFFEFF6FF),
              title: 'Import from Registry or Web URL',
              subtitle: 'AKC, OFA, K9-Data, UKC, ASCA, Embark, or paste text',
              onTap: () {
                Navigator.pop(context);
                onOpenRegistryImport();
              },
            ),
            const SizedBox(height: 10),
            _IntakeOptionTile(
              icon: Icons.pets_outlined,
              iconColor: const Color(0xFF92400E),
              bgColor: const Color(0xFFFFFBEB),
              title: 'Add Dog Profile Manually',
              subtitle: 'Start with Call Name & Sport; add registry & health details anytime',
              onTap: () {
                Navigator.pop(context);
                onAddDogManually();
              },
            ),
            if (onQuickLogRun != null) ...[
              const SizedBox(height: 10),
              _IntakeOptionTile(
                icon: Icons.edit_note,
                iconColor: const Color(0xFF0F766E),
                bgColor: const Color(0xFFF0FDFA),
                title: 'Ringside Quick-Log (Run / Show / Points)',
                subtitle: 'Pre-fills recent trial, handler, and eligible classes',
                onTap: () {
                  Navigator.pop(context);
                  onQuickLogRun!();
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _IntakeOptionTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final Color bgColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _IntakeOptionTile({
    required this.icon,
    required this.iconColor,
    required this.bgColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.grey.shade300),
        ),
        child: Row(
          children: [
            CircleAvatar(
              backgroundColor: bgColor,
              child: Icon(icon, color: iconColor, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(fontSize: 12, color: Colors.blueGrey)),
                ],
              ),
            ),
            const Icon(Icons.chevron_right, color: Colors.blueGrey),
          ],
        ),
      ),
    );
  }
}