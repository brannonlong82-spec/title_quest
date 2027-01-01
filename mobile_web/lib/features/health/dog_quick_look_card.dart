import 'package:flutter/material.dart';

class DogQuickLookCard extends StatelessWidget {
  final dynamic dog;
  final Map<String, dynamic>? quickLook;
  final List<dynamic> records;
  final String dogName;
  final VoidCallback? onEditTap;
  final VoidCallback? onAddCheckupTap;
  final VoidCallback? onAddVaccineTap;

  const DogQuickLookCard({
    super.key,
    required this.dog,
    this.quickLook,
    required this.records,
    required this.dogName,
    this.onEditTap,
    this.onAddCheckupTap,
    this.onAddVaccineTap,
  });

  DateTime? _parseIsoDate(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;
    return DateTime.tryParse(s.split('T').first);
  }

  String _ageLabel(String dobRaw, bool estimated) {
    final dob = _parseIsoDate(dobRaw);
    if (dob == null) return 'Not set';
    final now = DateTime.now();
    int years = now.year - dob.year;
    int months = now.month - dob.month;
    if (now.day < dob.day) months--;
    if (months < 0) {
      years--;
      months += 12;
    }
    final prefix = estimated ? '~' : '';
    if (years <= 0) return '$prefix$months mo';
    if (months == 0) return '$prefix$years yr';
    return '$prefix${years}y ${months}m';
  }

  ({String status, String detail, Color color}) _nextDueStatus(
    String recordType, {
    String? titleContains,
  }) {
    final matching = records.where((r) {
      if (r is! Map) return false;
      if ((r['record_type'] ?? '').toString() != recordType) return false;
      if (titleContains != null &&
          !(r['title'] ?? '')
              .toString()
              .toLowerCase()
              .contains(titleContains.toLowerCase())) {
        return false;
      }
      return true;
    }).toList();

    if (matching.isEmpty) {
      return (
        status: 'None logged',
        detail: 'Tap + to add',
        color: const Color(0xFF64748B),
      );
    }

    DateTime? soonest;
    for (final r in matching) {
      if (r is! Map) continue;
      final dt = _parseIsoDate((r['next_due_date'] ?? '').toString());
      if (dt == null) continue;
      if (soonest == null || dt.isBefore(soonest)) soonest = dt;
    }

    if (soonest == null) {
      return (
        status: 'Current',
        detail: 'No due date set',
        color: const Color(0xFF15803D),
      );
    }

    final diffDays = soonest.difference(DateTime.now()).inDays;
    final dateStr =
        '${soonest.year}-${soonest.month.toString().padLeft(2, '0')}-${soonest.day.toString().padLeft(2, '0')}';
    if (diffDays < 0) {
      return (
        status: 'Overdue',
        detail: 'Due $dateStr',
        color: const Color(0xFFB91C1C),
      );
    } else if (diffDays <= 30) {
      return (
        status: 'Due Soon',
        detail: 'Due $dateStr',
        color: const Color(0xFFB45309),
      );
    }
    return (
      status: 'Current',
      detail: 'Due $dateStr',
      color: const Color(0xFF15803D),
    );
  }

  Color _tempColor(String val) {
    switch (val.toLowerCase()) {
      case 'friendly':
      case 'good_with_kids':
      case 'dog_friendly':
      case 'cat_safe':
        return const Color(0xFF15803D);
      case 'cautious':
      case 'shy':
      case 'selective':
      case 'older_kids_only':
      case 'high_prey_drive':
        return const Color(0xFFB45309);
      case 'reactive':
      case 'bite_risk':
      case 'no_children':
      case 'same_sex_aggressive':
      case 'no_other_dogs':
      case 'keep_separate':
        return const Color(0xFFB91C1C);
      default:
        return const Color(0xFF64748B);
    }
  }

  String _prettyTag(String raw) => raw
      .replaceAll('_', ' ')
      .split(' ')
      .map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1)}')
      .join(' ');

  String _field(String key, [String fallback = '']) {
    if (quickLook != null && quickLook!.containsKey(key) && quickLook![key] != null) {
      return quickLook![key].toString();
    }
    if (dog is Map && dog[key] != null) return dog[key].toString();
    try {
      final json = dog.toJson();
      if (json is Map && json.containsKey(key) && json[key] != null) {
        return json[key].toString();
      }
    } catch (_) {}
    return fallback;
  }

  List<String> _handlingFlags() {
    final raw = quickLook?['temperament_handling_flags'] ?? (dog is Map ? dog['temperament_handling_flags'] : null);
    if (raw is List) {
      return raw.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList();
    }
    return const [];
  }

  @override
  Widget build(BuildContext context) {
    final dob = _field('date_of_birth');
    final dobEst = _field('dob_estimated') == 'true';
    final sexRaw = _field('sex', 'F').toUpperCase();
    final isAltered = _field('is_altered') == 'true';
    final sexLabel = sexRaw == 'M'
        ? (isAltered ? 'Male (Neutered)' : 'Male (Intact)')
        : (isAltered ? 'Female (Spayed)' : 'Female (Intact)');
    final weightRaw = _field('latest_weight_lbs');

    final checkup = _nextDueStatus('vet_exam', titleContains: 'annual');
    final vax = _nextDueStatus('vaccine');

    final vetName = _field('primary_vet_name');
    final vetPhone = _field('primary_vet_phone');
    final emergencyVet = _field('emergency_vet_info');
    final allergies = _field('allergies_meds');

    final insProvider = _field('pet_insurance_provider');
    final insPolicy = _field('pet_insurance_policy_number');
    final insPhone = _field('pet_insurance_phone');
    final insRenewal = _field('pet_insurance_renewal_date');

    final tempTags = <(String, String)>[
      ('People', _field('temperament_people', 'unknown')),
      ('Kids', _field('temperament_children', 'unknown')),
      ('Dogs', _field('temperament_dogs', 'unknown')),
      ('Animals', _field('temperament_other_animals', 'unknown')),
    ].where((e) => e.$2.isNotEmpty && e.$2 != 'unknown').toList();

    final handlingFlags = _handlingFlags();
    final hasVetRow = vetName.isNotEmpty || vetPhone.isNotEmpty || emergencyVet.isNotEmpty || allergies.isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFCBD5E1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.dashboard_customize_outlined,
                size: 18,
                color: Color(0xFF1E3A8A),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Quick Look • $dogName',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF0F172A),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              if (weightRaw.isNotEmpty && weightRaw != '0') ...[
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$weightRaw lb',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF334155),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
              ],
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFE0E7FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  sexLabel,
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF1E3A8A),
                  ),
                ),
              ),
              if (onEditTap != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Edit Quick Look',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  icon: const Icon(Icons.edit_outlined, size: 17, color: Color(0xFF1E3A8A)),
                  onPressed: onEditTap,
                ),
              ],
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _quickTile(
                  'DOB & Age',
                  dob.isEmpty ? 'Not set' : '${dobEst ? "~" : ""}$dob',
                  'Age: ${_ageLabel(dob, dobEst)}',
                  const Color(0xFF1E3A8A),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _quickTile(
                  'Annual Check-Up',
                  checkup.status,
                  checkup.detail,
                  checkup.color,
                  onTap: onAddCheckupTap,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _quickTile(
                  'Vaccinations',
                  vax.status,
                  vax.detail,
                  vax.color,
                  onTap: onAddVaccineTap,
                ),
              ),
            ],
          ),
          if (hasVetRow) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (vetName.isNotEmpty || vetPhone.isNotEmpty)
                    Row(
                      children: [
                        const Icon(Icons.local_hospital_outlined, size: 15, color: Color(0xFFB91C1C)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Vet: ${[vetName, vetPhone].where((s) => s.isNotEmpty).join(' • ')}',
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                          ),
                        ),
                      ],
                    ),
                  if (emergencyVet.isNotEmpty) ...[
                    if (vetName.isNotEmpty || vetPhone.isNotEmpty) const SizedBox(height: 3),
                    Text(
                      'Emergency: $emergencyVet',
                      style: const TextStyle(fontSize: 11, color: Color(0xFFB91C1C), fontWeight: FontWeight.w600),
                    ),
                  ],
                  if (allergies.isNotEmpty) ...[
                    if (vetName.isNotEmpty || vetPhone.isNotEmpty || emergencyVet.isNotEmpty) const SizedBox(height: 3),
                    Text(
                      'Allergies / Meds: $allergies',
                      style: const TextStyle(fontSize: 11, color: Color(0xFF92400E), fontWeight: FontWeight.w600),
                    ),
                  ],
                ],
              ),
            ),
          ],
          if (tempTags.isNotEmpty || handlingFlags.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ...tempTags.map((t) {
                  final c = _tempColor(t.$2);
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: c.withValues(alpha: 0.10),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: c.withValues(alpha: 0.35)),
                    ),
                    child: Text(
                      '${t.$1}: ${_prettyTag(t.$2)}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: c,
                      ),
                    ),
                  );
                }),
                ...handlingFlags.map(
                  (flag) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFEF2F2),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: const Color(0xFFFCA5A5)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.warning_amber_rounded, size: 12, color: Color(0xFFB91C1C)),
                        const SizedBox(width: 4),
                        Text(
                          flag,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFFB91C1C),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onEditTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.shield_outlined,
                    size: 17,
                    color: Color(0xFF0F766E),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      insProvider.isEmpty
                          ? 'Pet Insurance, Vet & Temperament: Tap to add'
                          : '$insProvider${insPolicy.isNotEmpty ? " • Policy #$insPolicy" : ""}${insRenewal.isNotEmpty ? " • Renews $insRenewal" : ""}${insPhone.isNotEmpty ? " • $insPhone" : ""}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: insProvider.isEmpty
                            ? const Color(0xFF64748B)
                            : const Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  if (onEditTap != null)
                    const Icon(Icons.chevron_right, size: 16, color: Color(0xFF94A3B8)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _quickTile(
    String label,
    String value,
    String sub,
    Color accent, {
    VoidCallback? onTap,
  }) {
    final tileContent = Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.w700,
              color: Color(0xFF64748B),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: accent,
            ),
          ),
          Text(
            sub,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10.5, color: Color(0xFF475569)),
          ),
        ],
      ),
    );
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: accent.withValues(alpha: 0.28)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: tileContent,
      ),
    );
  }
}
