import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../core/api_client.dart';

String _safePdfText(String input) {
  var s = input.trim();
  if (s.isEmpty) return '';
  s = s
      .replaceAll('\u2014', '-')
      .replaceAll('\u2013', '-')
      .replaceAll('\u2022', ' | ')
      .replaceAll('\u2018', "'")
      .replaceAll('\u2019', "'")
      .replaceAll('\u201c', '"')
      .replaceAll('\u201d', '"');
  // Strip control characters and unmapped Latin/Unicode symbols that render as boxes in standard PDF fonts
  final buf = StringBuffer();
  for (final codeUnit in s.runes) {
    if (codeUnit == 10 || codeUnit == 13 || codeUnit == 9) {
      buf.write(' ');
    } else if (codeUnit >= 32 && codeUnit <= 126) {
      buf.writeCharCode(codeUnit);
    } else if (codeUnit >= 192 && codeUnit <= 255) {
      buf.writeCharCode(codeUnit);
    }
  }
  return buf.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
}

String _readDogField(dynamic dog, String snakeKey, [String? camelProp]) {
  if (dog == null) return '';
  if (dog is Map) {
    return _safePdfText((dog[snakeKey] ?? (camelProp != null ? dog[camelProp] : '') ?? '').toString());
  }
  try {
    switch (snakeKey) {
      case 'id':
        return _safePdfText((dog.id ?? '').toString());
      case 'call_name':
        return _safePdfText((dog.callName ?? '').toString());
      case 'registered_name':
        return _safePdfText((dog.registeredName ?? '').toString());
      case 'breed':
        return _safePdfText((dog.breed ?? '').toString());
      case 'sex':
        return _safePdfText((dog.sex ?? '').toString());
      case 'akc_number':
        return _safePdfText((dog.akcNumber ?? '').toString());
      case 'microchip_number':
        return _safePdfText((dog.microchipNumber ?? '').toString());
      case 'chic_number':
        return _safePdfText((dog.chicNumber ?? '').toString());
      case 'sire_name':
        return _safePdfText((dog.sireName ?? '').toString());
      case 'dam_name':
        return _safePdfText((dog.damName ?? '').toString());
      default:
        return '';
    }
  } catch (_) {
    return '';
  }
}

String _categoryHeading(String recordType) {
  switch (recordType.toLowerCase().trim()) {
    case 'ofa_clearance':
      return 'OFA & CHIC Health Clearances';
    case 'dna_panel':
      return 'DNA & Genetic Panels';
    case 'vaccine':
      return 'Vaccines & Titers';
    default:
      return 'Veterinary, Cardiac, Eye & Reproductive Exams';
  }
}

String _formatCleanNotesForPdf(JsonObj rec) {
  final rawNotes = _safePdfText((rec['notes'] ?? '').toString());
  final lines = rawNotes
      .split(RegExp(r'\s*\|\s*|\n+'))
      .map((part) => part.trim())
      .where((part) =>
          part.isNotEmpty &&
          !part.startsWith('Imported from ') &&
          !part.startsWith('Imported via ') &&
          !part.startsWith('Source:') &&
          part != 'Entered manually')
      .toList();

  final srcRef = _safePdfText((rec['source_reference'] ?? '').toString());
  final srcSys = _safePdfText((rec['source_system'] ?? '').toString());
  if (srcRef.isNotEmpty) {
    lines.add('File: $srcRef');
  } else if (srcSys.isNotEmpty && srcSys != 'manual') {
    lines.add('Source: $srcSys');
  }
  return lines.isEmpty ? '-' : lines.join(' | ');
}

Future<Uint8List> buildHealthRecordPdfBytes({
  required dynamic dog,
  required List<JsonObj> records,
  String kennelName = '',
}) async {
  final doc = pw.Document();

  final rawCall = _readDogField(dog, 'call_name');
  final callName = rawCall.isEmpty ? 'Dog' : rawCall;
  final regName = _readDogField(dog, 'registered_name');
  final breed = _readDogField(dog, 'breed');
  final sex = _readDogField(dog, 'sex');
  final akcNum = _readDogField(dog, 'akc_number');
  final microchip = _readDogField(dog, 'microchip_number');
  final chicNum = _readDogField(dog, 'chic_number');
  final sireName = _readDogField(dog, 'sire_name');
  final damName = _readDogField(dog, 'dam_name');
  final safeKennel = _safePdfText(kennelName);

  final now = DateTime.now().toLocal();
  final generatedLabel =
      '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

  const categoryOrder = ['ofa_clearance', 'dna_panel', 'vaccine', 'vet_exam'];
  final grouped = <String, List<JsonObj>>{};
  for (final rec in records) {
    final rawType = (rec['record_type'] ?? 'vet_exam').toString().toLowerCase().trim();
    final key = categoryOrder.contains(rawType) ? rawType : 'vet_exam';
    grouped.putIfAbsent(key, () => <JsonObj>[]).add(rec);
  }

  const navy = PdfColor.fromInt(0xFF1E3A8A);
  const slate = PdfColor.fromInt(0xFF475569);
  const lightBg = PdfColor.fromInt(0xFFF8FAFC);
  const borderCol = PdfColor.fromInt(0xFFCBD5E1);

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.letter,
      margin: const pw.EdgeInsets.all(32),
      header: (pw.Context ctx) => pw.Container(
        padding: const pw.EdgeInsets.only(bottom: 10),
        margin: const pw.EdgeInsets.only(bottom: 14),
        decoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(color: navy, width: 2)),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Expanded(
              child: pw.Padding(
                padding: const pw.EdgeInsets.only(right: 16),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      'OFFICIAL HEALTH & OFA RECORD DOSSIER',
                      style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: navy),
                    ),
                    pw.SizedBox(height: 3),
                    pw.Text(
                      regName.isNotEmpty ? '$callName - $regName' : callName,
                      softWrap: true,
                      style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
            pw.SizedBox(
              width: 135,
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  if (safeKennel.isNotEmpty)
                    pw.Text(
                      safeKennel,
                      textAlign: pw.TextAlign.right,
                      softWrap: true,
                      style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold),
                    ),
                  pw.Text(
                    'Generated: $generatedLabel',
                    textAlign: pw.TextAlign.right,
                    style: const pw.TextStyle(fontSize: 8.5, color: slate),
                  ),
                  pw.Text(
                    'Title Quest Health Vault',
                    textAlign: pw.TextAlign.right,
                    style: const pw.TextStyle(fontSize: 8, color: slate),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      footer: (pw.Context ctx) => pw.Container(
        padding: const pw.EdgeInsets.only(top: 8),
        decoration: const pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(color: borderCol, width: 0.8)),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(
              'Confidential Canine Health & Clearance Summary | Title Quest',
              style: const pw.TextStyle(fontSize: 8, color: slate),
            ),
            pw.Text(
              'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
              style: const pw.TextStyle(fontSize: 8, color: slate),
            ),
          ],
        ),
      ),
      build: (pw.Context ctx) => [
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(12),
          decoration: pw.BoxDecoration(
            color: lightBg,
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
            border: pw.Border.all(color: borderCol, width: 0.8),
          ),
          child: pw.Wrap(
            spacing: 22,
            runSpacing: 8,
            children: [
              _metaItem('Call Name', callName),
              if (breed.isNotEmpty) _metaItem('Breed', breed),
              if (sex.isNotEmpty) _metaItem('Sex', sex),
              if (akcNum.isNotEmpty) _metaItem('AKC / Reg #', akcNum),
              if (microchip.isNotEmpty) _metaItem('Microchip #', microchip),
              if (chicNum.isNotEmpty) _metaItem('CHIC #', chicNum),
              if (sireName.isNotEmpty) _metaItem('Sire', sireName),
              if (damName.isNotEmpty) _metaItem('Dam', damName),
              _metaItem('Total Logged Records', '${records.length}'),
            ],
          ),
        ),
        pw.SizedBox(height: 16),
        if (records.isEmpty)
          pw.Container(
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: borderCol),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
            ),
            child: pw.Text(
              'No health clearances, DNA panels, or vaccination records have been logged for $callName yet.',
              style: const pw.TextStyle(fontSize: 11, color: slate),
            ),
          )
        else
          for (final catKey in categoryOrder)
            if (grouped.containsKey(catKey) && grouped[catKey]!.isNotEmpty) ...[
              pw.Text(
                _categoryHeading(catKey),
                style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: navy),
              ),
              pw.SizedBox(height: 6),
              pw.TableHelper.fromTextArray(
                border: pw.TableBorder.all(color: borderCol, width: 0.6),
                headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                headerDecoration: const pw.BoxDecoration(color: navy),
                cellStyle: const pw.TextStyle(fontSize: 8.5),
                cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                columnWidths: {
                  0: const pw.FlexColumnWidth(2.0),
                  1: const pw.FlexColumnWidth(1.3),
                  2: const pw.FlexColumnWidth(1.8),
                  3: const pw.FlexColumnWidth(1.3),
                  4: const pw.FlexColumnWidth(2.8),
                },
                headers: const ['Test / Vaccine', 'Result / Status', 'OFA / Cert #', 'Next Due', 'Notes & Provenance'],
                data: grouped[catKey]!.map((rec) {
                  final title = _safePdfText((rec['title'] ?? '').toString());
                  final result = _safePdfText((rec['result_or_status'] ?? '').toString());
                  final cert = _safePdfText((rec['cert_number'] ?? '').toString());
                  final adminDate = _safePdfText((rec['administered_date'] ?? '').toString());
                  final dueDate = _safePdfText((rec['next_due_date'] ?? '').toString());
                  final dueCell = dueDate.isNotEmpty
                      ? dueDate
                      : (adminDate.isNotEmpty ? 'Exam: $adminDate' : 'N/A');
                  final notesCell = _formatCleanNotesForPdf(rec);
                  return [
                    title.isEmpty ? 'Health Record' : title,
                    result.isEmpty ? 'N/A' : result,
                    cert.isEmpty ? 'N/A' : cert,
                    dueCell,
                    notesCell,
                  ];
                }).toList(),
              ),
              pw.SizedBox(height: 14),
            ],
      ],
    ),
  );

  return doc.save();
}

pw.Widget _metaItem(String label, String value) {
  return pw.Column(
    crossAxisAlignment: pw.CrossAxisAlignment.start,
    mainAxisSize: pw.MainAxisSize.min,
    children: [
      pw.Text(
        label.toUpperCase(),
        style: pw.TextStyle(fontSize: 7.5, fontWeight: pw.FontWeight.bold, color: const PdfColor.fromInt(0xFF64748B)),
      ),
      pw.SizedBox(height: 1),
      pw.Text(value, style: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold)),
    ],
  );
}

Future<void> exportAndShareHealthRecordPdf({
  required BuildContext context,
  required dynamic dog,
  required List<JsonObj> records,
  String kennelName = '',
  bool shareDirectly = false,
}) async {
  final rawCall = _readDogField(dog, 'call_name');
  final callName = rawCall.isEmpty ? 'Dog' : rawCall;
  final safeFileName = '${callName.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}_Health_Records.pdf';

  try {
    final bytes = await buildHealthRecordPdfBytes(
      dog: dog,
      records: records,
      kennelName: kennelName,
    );

    if (shareDirectly) {
      await Printing.sharePdf(bytes: bytes, filename: safeFileName);
    } else {
      await Printing.layoutPdf(
        name: safeFileName,
        onLayout: (_) async => bytes,
      );
    }
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not generate Health Record PDF: $e')),
      );
    }
  }
}