import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../../core/api_client.dart';

String _readDogField(dynamic dog, String snakeKey, [String? camelProp]) {
  if (dog == null) return '';
  if (dog is Map) {
    return (dog[snakeKey] ?? (camelProp != null ? dog[camelProp] : '') ?? '').toString().trim();
  }
  try {
    switch (snakeKey) {
      case 'id':
        return (dog.id ?? '').toString().trim();
      case 'call_name':
        return (dog.callName ?? '').toString().trim();
      case 'registered_name':
        return (dog.registeredName ?? '').toString().trim();
      case 'breed':
        return (dog.breed ?? '').toString().trim();
      case 'sex':
        return (dog.sex ?? '').toString().trim();
      case 'akc_number':
        return (dog.akcNumber ?? '').toString().trim();
      case 'microchip_number':
        return (dog.microchipNumber ?? '').toString().trim();
      case 'chic_number':
        return (dog.chicNumber ?? '').toString().trim();
      case 'sire_name':
        return (dog.sireName ?? '').toString().trim();
      case 'dam_name':
        return (dog.damName ?? '').toString().trim();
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

Future<Uint8List> buildHealthRecordPdfBytes({
  required dynamic dog,
  required List<JsonObj> records,
  String kennelName = '',
}) async {
  final doc = pw.Document();

  final callName = _readDogField(dog, 'call_name').isEmpty ? 'Dog' : _readDogField(dog, 'call_name');
  final regName = _readDogField(dog, 'registered_name');
  final breed = _readDogField(dog, 'breed');
  final sex = _readDogField(dog, 'sex');
  final akcNum = _readDogField(dog, 'akc_number');
  final microchip = _readDogField(dog, 'microchip_number');
  final chicNum = _readDogField(dog, 'chic_number');
  final sireName = _readDogField(dog, 'sire_name');
  final damName = _readDogField(dog, 'dam_name');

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
          crossAxisAlignment: pw.CrossAxisAlignment.end,
          children: [
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(
                  'OFFICIAL HEALTH & OFA RECORD DOSSIER',
                  style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: navy),
                ),
                pw.SizedBox(height: 2),
                pw.Text(
                  regName.isNotEmpty ? '$callName — $regName' : callName,
                  style: pw.TextStyle(fontSize: 17, fontWeight: pw.FontWeight.bold),
                ),
              ],
            ),
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                if (kennelName.isNotEmpty)
                  pw.Text(kennelName, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
                pw.Text('Generated: $generatedLabel', style: const pw.TextStyle(fontSize: 9, color: slate)),
                pw.Text('Title Quest Health Vault', style: const pw.TextStyle(fontSize: 8, color: slate)),
              ],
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
              'Confidential Canine Health & Clearance Summary • Title Quest',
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
        // Vital Identity Card
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(12),
          decoration: pw.BoxDecoration(
            color: lightBg,
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
            border: pw.Border.all(color: borderCol, width: 0.8),
          ),
          child: pw.Wrap(
            spacing: 24,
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
                cellStyle: const pw.TextStyle(fontSize: 9),
                cellPadding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                columnWidths: {
                  0: const pw.FlexColumnWidth(2.4),
                  1: const pw.FlexColumnWidth(1.5),
                  2: const pw.FlexColumnWidth(1.6),
                  3: const pw.FlexColumnWidth(1.3),
                  4: const pw.FlexColumnWidth(2.6),
                },
                headers: const ['Test / Vaccine', 'Result / Status', 'OFA / Cert #', 'Next Due', 'Notes & Provenance'],
                data: grouped[catKey]!.map((rec) {
                  final title = (rec['title'] ?? '').toString();
                  final result = (rec['result_or_status'] ?? '—').toString();
                  final cert = (rec['cert_number'] ?? '—').toString();
                  final due = (rec['next_due_date'] ?? '—').toString();
                  final rawNotes = (rec['notes'] ?? '').toString().replaceAll('\n', ' • ').trim();
                  final srcSys = (rec['source_system'] ?? '').toString().trim();
                  final srcRef = (rec['source_reference'] ?? '').toString().trim();
                  final admDate = (rec['administered_date'] ?? '').toString().trim();
                  final metaParts = <String>[
                    if (admDate.isNotEmpty) 'Date: $admDate',
                    if (rawNotes.isNotEmpty) rawNotes,
                    if (srcSys.isNotEmpty || srcRef.isNotEmpty) 'Source: $srcSys' + (srcRef.isNotEmpty ? ' ($srcRef)' : ''),
                  ];
                  final notes = metaParts.join(' • ');
                  return [
                    title,
                    result.isEmpty ? '—' : result,
                    cert.isEmpty ? '—' : cert,
                    due.isEmpty ? '—' : due,
                    notes.isEmpty ? '—' : notes,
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
      pw.Text(value, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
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
  final callName = _readDogField(dog, 'call_name').isEmpty ? 'Dog' : _readDogField(dog, 'call_name');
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