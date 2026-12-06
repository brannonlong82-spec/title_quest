import 'package:flutter/material.dart';
import 'data_conflict_resolution_sheet.dart';

Future<Map<String, dynamic>> applyImportWithConflictCheck({
  required BuildContext context,
  required String dogName,
  required Map<String, dynamic> existingDog,
  required Map<String, dynamic> incomingFields,
  String existingSource = 'Current Profile',
  String incomingSource = 'Imported Document',
}) async {
  final merged = Map<String, dynamic>.from(incomingFields);
  final conflicts = <DataFieldConflict>[];

  const specs = [
    ('color', 'Coat Color', 'identification', true),
    ('registered_name', 'Registered Name', 'identification', false),
    ('breed', 'Breed', 'identification', false),
    ('sex', 'Sex', 'identification', false),
    ('date_of_birth', 'Date of Birth', 'identification', false),
    ('akc_number', 'AKC / Registry #', 'identification', false),
    ('microchip_number', 'Microchip #', 'identification', false),
    ('sire_name', 'Sire', 'pedigree', false),
    ('dam_name', 'Dam', 'pedigree', false),
    ('breeder_name', 'Breeder', 'pedigree', false),
  ];

  for (final sp in specs) {
    final key = sp.$1;
    final label = sp.$2;
    final cat = sp.$3;
    final keepBoth = sp.$4;

    final existingVal = (existingDog[key] ?? '').toString().trim();
    final incomingVal = (incomingFields[key] ?? '').toString().trim();

    if (incomingVal.isEmpty) {
      if (existingVal.isNotEmpty) {
        merged[key] = existingVal;
      }
      continue;
    }

    if (existingVal.isEmpty) {
      merged[key] = incomingVal;
      continue;
    }

    if (existingVal.toLowerCase() != incomingVal.toLowerCase()) {
      conflicts.add(
        DataFieldConflict(
          fieldName: key,
          label: label,
          category: cat,
          existingValue: existingVal,
          existingSource: existingSource,
          incomingValue: incomingVal,
          incomingSource: incomingSource,
          supportsKeepBoth: keepBoth,
          choice: ConflictChoice.change,
        ),
      );
    }
  }

  if (conflicts.isEmpty || !context.mounted) {
    return merged;
  }

  final resolved = await showModalBottomSheet<List<DataFieldConflict>>(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => DataConflictResolutionSheet(
      dogName: dogName,
      conflicts: conflicts,
    ),
  );

  if (resolved != null) {
    for (final c in resolved) {
      merged[c.fieldName] = c.resolvedValue;
    }
  }

  return merged;
}