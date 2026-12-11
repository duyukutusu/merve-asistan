import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../data/database.dart';
import '../data/enums.dart';
import 'common.dart';

/// Çıktıda gösterilen saat aralığı (takvim ekranıyla aynı).
const _firstHour = 8;
const _lastHour = 21;

/// Haftayı yazıcı penceresiyle yazdırır (A4 yatay, tek sayfa).
Future<void> printWeek(AppDatabase db, DateTime start) async {
  final end = start.add(const Duration(days: 7));
  final items = await db.watchAppointments(start, end).first;
  final bytes = await buildWeekPdf(start, items);
  await Printing.layoutPdf(
    name: 'Hafta ${dayMonth.format(start)}',
    format: PdfPageFormat.a4.landscape,
    onLayout: (_) async => bytes,
  );
}

/// [start] pazartesisinden başlayan haftanın tek sayfalık PDF'i.
/// İptal edilen randevular çıktıya girmez.
Future<Uint8List> buildWeekPdf(
  DateTime start,
  List<AppointmentView> items,
) async {
  final regular = pw.Font.ttf(
    await rootBundle.load('assets/fonts/PlusJakartaSans-Regular.ttf'),
  );
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/fonts/PlusJakartaSans-Bold.ttf'),
  );
  final days = [for (var i = 0; i < 7; i++) start.add(Duration(days: i))];
  final shown = items
      .where((v) => v.appointment.status != AppointmentStatus.iptal)
      .toList();

  final doc = pw.Document(
    theme: pw.ThemeData.withFont(base: regular, bold: bold),
  );
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4.landscape,
      margin: const pw.EdgeInsets.all(24),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            'Haftalık program · ${dayMonth.format(days.first)} – '
            '${dayMonth.format(days.last)} ${days.last.year}',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          pw.Expanded(
            child: pw.LayoutBuilder(
              builder: (context, box) => _grid(days, shown, box!),
            ),
          ),
        ],
      ),
    ),
  );
  return doc.save();
}

pw.Widget _grid(
  List<DateTime> days,
  List<AppointmentView> items,
  pw.BoxConstraints box,
) {
  const hourCol = 34.0;
  const headerH = 16.0;
  final colW = (box.maxWidth - hourCol) / 7;
  final gridH = box.maxHeight - headerH;
  final pxPerMin = gridH / ((_lastHour - _firstHour) * 60);
  const line = PdfColors.grey400;

  return pw.Column(
    children: [
      pw.SizedBox(
        height: headerH,
        child: pw.Row(
          children: [
            pw.SizedBox(width: hourCol),
            for (final d in days)
              pw.SizedBox(
                width: colW,
                child: pw.Text(
                  '${shortWeekday.format(d)} ${d.day}',
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(
                    fontSize: 10,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
          ],
        ),
      ),
      pw.SizedBox(
        height: gridH,
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: hourCol,
              height: gridH,
              child: pw.Stack(
                children: [
                  for (var h = _firstHour; h < _lastHour; h++)
                    pw.Positioned(
                      top: (h - _firstHour) * 60 * pxPerMin + 1,
                      left: 0,
                      child: pw.Text(
                        '${h.toString().padLeft(2, '0')}:00',
                        style: const pw.TextStyle(
                          fontSize: 8,
                          color: PdfColors.grey700,
                        ),
                      ),
                    ),
                ],
              ),
            ),
            for (final d in days)
              pw.Container(
                width: colW,
                height: gridH,
                decoration: const pw.BoxDecoration(
                  border: pw.Border(
                    left: pw.BorderSide(color: line, width: 0.5),
                    right: pw.BorderSide(color: line, width: 0.5),
                    bottom: pw.BorderSide(color: line, width: 0.5),
                  ),
                ),
                child: pw.Stack(
                  children: [
                    for (var h = _firstHour; h < _lastHour; h++)
                      pw.Positioned(
                        top: (h - _firstHour) * 60 * pxPerMin,
                        left: 0,
                        right: 0,
                        child: pw.Container(height: 0.5, color: line),
                      ),
                    for (final v in items)
                      if (dateOnly(v.appointment.startsAt) == d)
                        ?_tile(v, pxPerMin),
                  ],
                ),
              ),
          ],
        ),
      ),
    ],
  );
}

pw.Widget? _tile(AppointmentView v, double pxPerMin) {
  final a = v.appointment;
  final startMin = (a.startsAt.hour - _firstHour) * 60 + a.startsAt.minute;
  if (startMin < 0 || startMin >= (_lastHour - _firstHour) * 60) return null;
  final endMin = (startMin + a.durationMin).clamp(
    0,
    (_lastHour - _firstHour) * 60,
  );
  final note = [
    if (a.kind != AppointmentKind.seans) a.kind.label,
    if (a.status == AppointmentStatus.gelmedi) a.status.label,
  ].join(' · ');
  return pw.Positioned(
    top: startMin * pxPerMin + 0.5,
    left: 1.5,
    right: 1.5,
    child: pw.Container(
      height: (endMin - startMin) * pxPerMin - 1,
      padding: const pw.EdgeInsets.symmetric(horizontal: 3, vertical: 1.5),
      decoration: const pw.BoxDecoration(
        color: PdfColors.grey200,
        border: pw.Border(
          left: pw.BorderSide(color: PdfColors.grey800, width: 2),
        ),
      ),
      child: pw.Text(
        '${hm.format(a.startsAt)} ${v.displayName}'
        '${note.isEmpty ? '' : ' · $note'}',
        style: const pw.TextStyle(fontSize: 8),
        overflow: pw.TextOverflow.clip,
      ),
    ),
  );
}
