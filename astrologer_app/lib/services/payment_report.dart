import 'dart:io';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:permission_handler/permission_handler.dart';

/// Payment Report PDF for one period of the Earnings tab, and saving it on the device.
class PaymentReport {
  PaymentReport._();

  static const _brand = PdfColor.fromInt(0xFFD9661C);
  static const _ink = PdfColor.fromInt(0xFF2B1A10);
  static const _muted = PdfColor.fromInt(0xFF7A6A5E);
  static const _line = PdfColor.fromInt(0xFFEADFD2);
  static const _soft = PdfColor.fromInt(0xFFFFF6EC);

  static String _rs(num v) {
    final neg = v < 0;
    final s = v.abs().toStringAsFixed(2);
    final parts = s.split('.');
    // Indian digit grouping: 12,34,567.89
    var whole = parts[0];
    if (whole.length > 3) {
      final last3 = whole.substring(whole.length - 3);
      var rest = whole.substring(0, whole.length - 3);
      final groups = <String>[];
      while (rest.length > 2) {
        groups.insert(0, rest.substring(rest.length - 2));
        rest = rest.substring(0, rest.length - 2);
      }
      if (rest.isNotEmpty) groups.insert(0, rest);
      whole = '${groups.join(',')},$last3';
    }
    return '${neg ? '-' : ''}₹$whole.${parts[1]}';
  }

  static String _date(DateTime d) {
    const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    return '${d.day} ${m[d.month - 1]} ${d.year}';
  }

  static String _time(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  /// File name like "GrahVarta-Payment-Report-2026-12-01-to-2026-12-04.pdf".
  static String fileName(DateTime from, DateTime to) {
    String ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    return from == to ? 'GrahVarta-Payment-Report-${ymd(from)}.pdf' : 'GrahVarta-Payment-Report-${ymd(from)}-to-${ymd(to)}.pdf';
  }

  /// Builds the PDF. [range] is the `range` object of GET /astrologers/me/earnings;
  /// [wallet] is the `data` of GET /astrologers/me/wallet (may be empty).
  static Future<Uint8List> build({
    required String astrologerName,
    required DateTime from,
    required DateTime to,
    required String periodLabel,
    required Map<String, dynamic> range,
    required Map<String, dynamic> wallet,
  }) async {
    final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Regular.ttf'));
    final semiBold = pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-SemiBold.ttf'));
    final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Inter-Bold.ttf'));
    final theme = pw.ThemeData.withFont(base: regular, bold: bold);

    final w = Map<String, dynamic>.from((wallet['wallet'] as Map?) ?? const {});
    final balance = (w['balance'] as num?) ?? 0;
    final lifetime = (w['total_earned'] as num?) ?? 0;
    final earned = (range['earned'] as num?) ?? 0;
    final sessions = (range['sessions'] as num?) ?? 0;
    final avg = (range['average_per_session'] as num?) ?? 0;
    final b = Map<String, dynamic>.from((range['breakdown'] as Map?) ?? const {});
    final items = ((range['items'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    final now = DateTime.now();
    final period = from == to ? _date(from) : '${_date(from)} – ${_date(to)}';

    pw.TextStyle st(double size, {pw.Font? font, PdfColor color = _ink}) => pw.TextStyle(font: font, fontSize: size, color: color);

    pw.Widget stat(String label, String value) => pw.Expanded(
          child: pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(color: _soft, borderRadius: pw.BorderRadius.circular(6), border: pw.Border.all(color: _line)),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(label, style: st(8.5, color: _muted)),
              pw.SizedBox(height: 3),
              pw.Text(value, style: st(13, font: bold)),
            ]),
          ),
        );

    pw.Widget cell(String text, {bool head = false, bool right = false}) => pw.Padding(
          padding: const pw.EdgeInsets.symmetric(horizontal: 6, vertical: 5),
          child: pw.Text(text, textAlign: right ? pw.TextAlign.right : pw.TextAlign.left, style: st(9, font: head ? semiBold : regular, color: head ? _muted : _ink)),
        );

    String kind(Map<String, dynamic> it) => it['type'] == 'video' ? 'Video call' : it['type'] == 'voice' ? 'Voice call' : 'Chat';
    Map<String, dynamic> part(String k) => Map<String, dynamic>.from((b[k] as Map?) ?? const {});

    final doc = pw.Document(title: 'GrahVarta Payment Report', author: 'GrahVarta');
    doc.addPage(pw.MultiPage(
      theme: theme,
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.fromLTRB(36, 36, 36, 40),
      header: (ctx) => ctx.pageNumber == 1
          ? pw.SizedBox()
          : pw.Padding(padding: const pw.EdgeInsets.only(bottom: 8), child: pw.Text('Payment Report · $period', style: st(8.5, color: _muted))),
      footer: (ctx) => pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('GrahVarta · Generated ${_date(now)}, ${_time(now)} IST', style: st(8, color: _muted)),
        pw.Text('Page ${ctx.pageNumber} of ${ctx.pagesCount}', style: st(8, color: _muted)),
      ]),
      build: (ctx) => [
        // Title
        pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Expanded(
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text('GrahVarta', style: st(11, font: bold, color: _brand)),
              pw.SizedBox(height: 4),
              pw.Text('Payment Report', style: st(22, font: bold)),
              pw.SizedBox(height: 4),
              pw.Text(astrologerName, style: st(11, font: semiBold)),
            ]),
          ),
          pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
            pw.Text('Period', style: st(8.5, color: _muted)),
            pw.Text(periodLabel, style: st(11, font: semiBold)),
            pw.Text(period, style: st(9, color: _muted)),
          ]),
        ]),
        pw.SizedBox(height: 14),
        pw.Divider(color: _line),
        pw.SizedBox(height: 10),

        // Summary
        pw.Row(children: [
          stat('Earnings in this period', _rs(earned)),
          pw.SizedBox(width: 8),
          stat('Sessions', '$sessions'),
          pw.SizedBox(width: 8),
          stat('Average per session', _rs(avg)),
        ]),
        pw.SizedBox(height: 8),
        pw.Row(children: [
          stat('Wallet balance (today)', _rs(balance)),
          pw.SizedBox(width: 8),
          stat('Lifetime earnings', _rs(lifetime)),
        ]),
        pw.SizedBox(height: 18),

        // Breakdown
        pw.Text('Earnings by type', style: st(12, font: semiBold)),
        pw.SizedBox(height: 6),
        pw.Table(
          border: pw.TableBorder(horizontalInside: const pw.BorderSide(color: _line), bottom: const pw.BorderSide(color: _line)),
          columnWidths: const {0: pw.FlexColumnWidth(3), 1: pw.FlexColumnWidth(2), 2: pw.FlexColumnWidth(2), 3: pw.FlexColumnWidth(2)},
          children: [
            pw.TableRow(decoration: const pw.BoxDecoration(color: _soft), children: [cell('Type', head: true), cell('Sessions', head: true, right: true), cell('Minutes', head: true, right: true), cell('Earned', head: true, right: true)]),
            for (final (k, label) in [('chat', 'Chat'), ('voice', 'Voice call'), ('video', 'Video call'), ('booked', 'Booked sessions')])
              pw.TableRow(children: [
                cell(label),
                cell('${part(k)['n'] ?? 0}', right: true),
                cell('${part(k)['minutes'] ?? 0}', right: true),
                cell(_rs((part(k)['earned'] as num?) ?? 0), right: true),
              ]),
            pw.TableRow(children: [cell('Total', head: true), cell('$sessions', right: true), cell(''), cell(_rs(earned), right: true)]),
          ],
        ),
        pw.SizedBox(height: 18),

        // Sessions
        pw.Text('Sessions', style: st(12, font: semiBold)),
        pw.SizedBox(height: 6),
        if (items.isEmpty)
          pw.Text('No paid sessions in this period.', style: st(9.5, color: _muted))
        else
          pw.Table(
            border: pw.TableBorder(horizontalInside: const pw.BorderSide(color: _line), bottom: const pw.BorderSide(color: _line)),
            columnWidths: const {0: pw.FlexColumnWidth(2.6), 1: pw.FlexColumnWidth(2.2), 2: pw.FlexColumnWidth(2.2), 3: pw.FlexColumnWidth(1.4), 4: pw.FlexColumnWidth(1.8)},
            children: [
              pw.TableRow(decoration: const pw.BoxDecoration(color: _soft), children: [cell('Date & time', head: true), cell('Client', head: true), cell('Type', head: true), cell('Minutes', head: true, right: true), cell('Earned', head: true, right: true)]),
              for (final it in items)
                pw.TableRow(children: [
                  cell(() {
                    final d = DateTime.tryParse('${it['started_at'] ?? it['created_at']}')?.toLocal();
                    return d == null ? '' : '${_date(d)}, ${_time(d)}';
                  }()),
                  cell('${it['user_name'] ?? 'User'}'),
                  cell('${kind(it)}${it['booked'] == true ? ' (booked)' : ''}'),
                  cell('${((it['seconds'] as num? ?? 0) / 60).ceil()}', right: true),
                  cell(_rs((it['earned'] as num?) ?? 0), right: true),
                ]),
            ],
          ),
        if (items.length >= 200)
          pw.Padding(padding: const pw.EdgeInsets.only(top: 6), child: pw.Text('Showing the latest 200 sessions of this period.', style: st(8.5, color: _muted))),
        pw.SizedBox(height: 18),
        pw.Text(
          'Amounts are your share after the platform fee. Dates and times are in India time (IST). '
          'Payouts are processed by the GrahVarta team; contact support@grahvarta.com for payout details.',
          style: st(8.5, color: _muted),
        ),
      ],
    ));
    return doc.save();
  }
}

/// Saves files into the device's Downloads (Android) or the app's Files folder (iOS), and opens them.
class DeviceDownloads {
  DeviceDownloads._();
  static const _channel = MethodChannel('grahvarta/downloads');

  /// Returns a reference to pass to [open]. Throws a [PlatformException] if saving fails.
  static Future<String> save(String name, Uint8List bytes, {String mime = 'application/pdf'}) async {
    Future<String> attempt() async => (await _channel.invokeMethod<String>('save', {'name': name, 'bytes': bytes, 'mime': mime}))!;
    try {
      return await attempt();
    } on PlatformException catch (e) {
      // Android 9 and older need the storage permission for the Downloads folder
      if (e.code == 'permission' && Platform.isAndroid && await Permission.storage.request().isGranted) return attempt();
      rethrow;
    }
  }

  static Future<bool> open(String ref, {String mime = 'application/pdf'}) async =>
      await _channel.invokeMethod<bool>('open', {'ref': ref, 'mime': mime}) ?? false;

  /// Where the user can find the file later.
  static String get savedWhere => Platform.isIOS ? 'Files › On My iPhone › Grahvarta Astro' : 'Downloads';
}
