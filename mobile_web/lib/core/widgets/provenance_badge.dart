import 'package:flutter/material.dart';

class ProvenanceBadge extends StatelessWidget {
  final String sourceSystem;
  final String sourceReference;
  final DateTime? importedAt;

  const ProvenanceBadge({
    super.key,
    required this.sourceSystem,
    this.sourceReference = '',
    this.importedAt,
  });

  String _formatSourceLabel(String sys) {
    switch (sys.toLowerCase()) {
      case 'akc_org':
        return 'AKC.org';
      case 'ofa_org':
        return 'OFA.org';
      case 'k9_data':
        return 'K9-Data.org';
      case 'vet_pdf':
        return 'Vet Record PDF';
      case 'ocr_scan':
        return 'OCR Document Scan';
      case 'ukc_org':
        return 'UKC';
      case 'asca_org':
        return 'ASCA';
      case 'embark_dna':
        return 'Embark DNA';
      case 'manual':
        return 'Manual Entry';
      default:
        return sys;
    }
  }

  String _formatTimestamp(DateTime dt) {
    final local = dt.toLocal();
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final minute = local.minute.toString().padLeft(2, '0');
    final amPm = local.hour >= 12 ? 'PM' : 'AM';
    return '${months[local.month - 1]} ${local.day}, ${local.year} at $hour12:$minute $amPm';
  }

  @override
  Widget build(BuildContext context) {
    final label = _formatSourceLabel(sourceSystem);
    final isImported = sourceSystem.toLowerCase() != 'manual' && importedAt != null;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: isImported ? const Color(0xFFECFDF5) : const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: isImported ? const Color(0xFFA7F3D0) : const Color(0xFFCBD5E1),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isImported ? Icons.verified_outlined : Icons.edit_note,
            size: 13,
            color: isImported ? const Color(0xFF065F46) : const Color(0xFF475569),
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              isImported
                  ? 'Imported from $label • ${_formatTimestamp(importedAt!)}'
                  : 'Entered manually',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: isImported ? const Color(0xFF065F46) : const Color(0xFF475569),
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}