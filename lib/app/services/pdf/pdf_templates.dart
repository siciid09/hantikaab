import 'dart:typed_data';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import 'package:printing/printing.dart';
import 'pdf_theme.dart';
import 'pdf_components.dart';

class PdfTemplates {
  // --- CORE SETUP ---
  static Future<pw.Document> _initDocument() async {
    final fontRegular = await PdfGoogleFonts.poppinsRegular();
    final fontBold = await PdfGoogleFonts.poppinsBold();
    return pw.Document(
      theme: pw.ThemeData.withFont(
        base: fontRegular,
        bold: fontBold,
      ),
    );
  }

  static Future<pw.ImageProvider?> _fetchLogo(dynamic url) async {
    if (url == null || url.toString().isEmpty) return null;
    try {
      final response = await http.get(Uri.parse(url.toString()));
      if (response.statusCode == 200) return pw.MemoryImage(response.bodyBytes);
    } catch (e) {
      print("Logo Error: $e");
    }
    return null;
  }

  static PdfStyle _getStyle(String? planId, String? preference) {
    final plan = (planId ?? 'trial').toLowerCase();
    final pref = (preference ?? 'default').toLowerCase();
    bool isPremiumPlan =
        ['business', 'pro', 'unlimited', 'lifetime'].contains(plan);
    bool isModernPlan =
        ['standard', 'business', 'pro', 'unlimited', 'lifetime'].contains(plan);

    if (pref == 'premium' && isPremiumPlan) return PdfStyle.premium;
    if (pref == 'modern' && isModernPlan) return PdfStyle.modern;
    return PdfStyle.defaultStyle;
  }

  static String _formatCurrency(dynamic amount, String? currency) {
    final safeCurrency = currency ?? 'USD';
    final safeAmount = double.tryParse(amount.toString()) ?? 0.0;
    final fmt = NumberFormat("#,##0.00", "en_US");
    return "$safeCurrency ${fmt.format(safeAmount)}";
  }

  // ===========================================================================
  // 1. INVOICE / SALE REPORT (SPEED OPTIMIZED)
  // ===========================================================================
  static Future<Uint8List> generateInvoice({
    required Map<String, dynamic> saleData,
    required Map<String, dynamic> store,
    required String planId,
    required String templatePreference,
    pw.ImageProvider? preloadedLogo, // Added for speed
  }) async {
    final pdf = await _initDocument();
    // Use preloaded logo if available, otherwise fetch
    final logo = preloadedLogo ?? await _fetchLogo(store['logoUrl']);
    final style = _getStyle(planId, templatePreference);

    final currency = (saleData['invoiceCurrency'] ?? 'USD').toString();
    final invoiceId = (saleData['invoiceId'] ?? 'N/A').toString();
    final dateStr =
        (saleData['createdAt'] ?? DateTime.now().toIso8601String()).toString();

    DateTime parsedDate;
    try {
      parsedDate = DateTime.parse(dateStr);
    } catch (e) {
      parsedDate = DateTime.now();
    }
    final formattedDate = DateFormat('dd MMM, yyyy').format(parsedDate);

    // Prepare Customer Info
    final customerName = (saleData['customerName'] ?? 'Customer').toString();
    final customerPhone = (saleData['customerPhone'] ?? '').toString();
    final customerAddress = (saleData['customerAddress'] ?? '').toString();

    final List<List<String>> tableData =
        (saleData['items'] as List? ?? []).map<List<String>>((item) {
      final qty = double.tryParse(item['quantity'].toString()) ?? 0;
      final price = double.tryParse(item['pricePerUnit'].toString()) ?? 0;
      final subtotal = item['subtotal'] ?? (qty * price);

      return [
        (item['productName'] ?? 'Item').toString(),
        qty.toStringAsFixed(0),
        _formatCurrency(price, currency),
        _formatCurrency(subtotal, currency),
      ];
    }).toList();

    pdf.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: style == PdfStyle.defaultStyle
            ? const pw.EdgeInsets.all(40)
            : pw.EdgeInsets.zero,
        build: (context) {
          return pw.Column(children: [
            // --- 1. HEADER ---
            PdfComponents.buildHeader(
                style: style,
                title: 'INVOICE',
                store: store,
                logo: logo,
                invoiceNumber: invoiceId,
                invoiceDate: formattedDate),

            // --- 2. BODY ---
            pw.Expanded(
                child: pw.Padding(
              padding: const pw.EdgeInsets.all(40),
              child: pw.Column(children: [
                // Bill To Section
                pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.start,
                    children: [
                      pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text("BILL TO:",
                                style: pw.TextStyle(
                                    fontWeight: pw.FontWeight.bold,
                                    color: PdfColorsExt.gray600)),
                            pw.SizedBox(height: 4),
                            pw.Text(customerName,
                                style: pw.TextStyle(
                                    fontWeight: pw.FontWeight.bold,
                                    fontSize: 14)),
                            if (customerAddress.isNotEmpty)
                              pw.Text(customerAddress),
                            if (customerPhone.isNotEmpty)
                              pw.Text(customerPhone),
                          ])
                    ]),
                pw.SizedBox(height: 25),

                // Table
                PdfComponents.buildTable(
                    style: style,
                    headers: ['ITEM', 'QTY', 'PRICE', 'TOTAL'],
                    data: tableData,
                    alignment: {
                      0: pw.Alignment.centerLeft,
                      1: pw.Alignment.center,
                      2: pw.Alignment.centerRight,
                      3: pw.Alignment.centerRight
                    }),
                pw.SizedBox(height: 20),

                // Totals
                pw.Row(mainAxisAlignment: pw.MainAxisAlignment.end, children: [
                  pw.Container(
                      width: 220,
                      child: pw.Column(children: [
                        _buildTotalRow("Subtotal",
                            _formatCurrency(saleData['totalAmount'], currency)),
                        _buildTotalRow("Paid",
                            _formatCurrency(saleData['totalPaid'], currency)),
                        pw.Divider(),
                        _buildTotalRow("Balance Due",
                            _formatCurrency(saleData['debtAmount'], currency),
                            isBold: true, style: style),
                      ]))
                ])
              ]),
            )),

            // --- 3. FOOTER ---
            PdfComponents.buildFooter(
                style: style,
                storeName:
                    (store['storeName'] ?? store['name'] ?? '').toString()),
          ]);
        }));
    return pdf.save();
  }

  // Helper for Totals
  static pw.Widget _buildTotalRow(String label, String value,
      {bool isBold = false, PdfStyle style = PdfStyle.defaultStyle}) {
    PdfColor valueColor = PdfColorsExt.black;
    if (isBold && style == PdfStyle.premium)
      valueColor = PdfColorsExt.premiumDark;
    if (isBold && style == PdfStyle.defaultStyle)
      valueColor = PdfColors.red; // Highlight debt in default

    return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 4),
        child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(label,
                  style: pw.TextStyle(
                      fontWeight: isBold ? pw.FontWeight.bold : null)),
              pw.Text(value,
                  style: pw.TextStyle(
                      fontWeight: isBold ? pw.FontWeight.bold : null,
                      color: valueColor)),
            ]));
  }

  // --- OTHER REPORTS (SPEED OPTIMIZED) ---

  static Future<Uint8List> generateInventoryReport({
    required List<dynamic> products,
    required Map<String, dynamic> store,
    required String planId,
    required String templatePreference,
    pw.ImageProvider? preloadedLogo, // Added for speed
  }) async {
    final pdf = await _initDocument();
    final logo = preloadedLogo ?? await _fetchLogo(store['logoUrl']);
    final style = _getStyle(planId, templatePreference);

    final List<List<String>> tableData = products
        .map<List<String>>((p) => [
              (p['name'] ?? 'Unknown').toString(),
              (p['category'] ?? 'General').toString(),
              (p['quantity'] ?? 0).toString(),
              _formatCurrency(p['salePrice'], 'USD'),
            ])
        .toList();

    pdf.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: style == PdfStyle.defaultStyle
            ? const pw.EdgeInsets.all(40)
            : pw.EdgeInsets.zero,
        build: (context) {
          return pw.Column(children: [
            PdfComponents.buildHeader(
                style: style,
                title: 'INVENTORY',
                store: store,
                logo: logo,
                subTitle: 'Total Items: ${products.length}'),
            pw.Expanded(
                child: pw.Padding(
              padding: const pw.EdgeInsets.all(40),
              child: PdfComponents.buildTable(
                  style: style,
                  headers: ['PRODUCT', 'CATEGORY', 'STOCK', 'PRICE'],
                  data: tableData,
                  alignment: {
                    0: pw.Alignment.centerLeft,
                    1: pw.Alignment.centerLeft,
                    2: pw.Alignment.center,
                    3: pw.Alignment.centerRight
                  }),
            )),
            PdfComponents.buildFooter(
                style: style, storeName: (store['storeName'] ?? '').toString()),
          ]);
        }));
    return pdf.save();
  }

  static Future<Uint8List> generateDebtsReport({
    required List<dynamic> debts,
    required Map<String, dynamic> store,
    required String planId,
    required String templatePreference,
    pw.ImageProvider? preloadedLogo,
    required String title, // Added for speed
  }) async {
    final pdf = await _initDocument();
    final logo = preloadedLogo ?? await _fetchLogo(store['logoUrl']);
    final style = _getStyle(planId, templatePreference);
    double totalDue = 0;
    final List<List<String>> tableData = debts.map<List<String>>((d) {
      totalDue += double.tryParse((d['amountDue'] ?? 0).toString()) ?? 0;
      return [
        (d['clientName'] ?? 'Client').toString(),
        (d['clientPhone'] ?? '').toString(),
        (d['status'] ?? 'Pending').toString().toUpperCase(),
        _formatCurrency(d['amountDue'], (d['currency'] ?? 'USD').toString()),
      ];
    }).toList();
    pdf.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: style == PdfStyle.defaultStyle
            ? const pw.EdgeInsets.all(40)
            : pw.EdgeInsets.zero,
        build: (context) {
          return pw.Column(children: [
            PdfComponents.buildHeader(
                style: style,
                title: 'DEBTS REPORT',
                store: store,
                logo: logo,
                subTitle:
                    'Total Outstanding: ${_formatCurrency(totalDue, "USD")}'),
            pw.Expanded(
                child: pw.Padding(
              padding: const pw.EdgeInsets.all(40),
              child: PdfComponents.buildTable(
                style: style,
                headers: ['CUSTOMER', 'PHONE', 'STATUS', 'DUE'],
                data: tableData,
              ),
            )),
            PdfComponents.buildFooter(
                style: style, storeName: (store['storeName'] ?? '').toString()),
          ]);
        }));
    return pdf.save();
  }

  static Future<Uint8List> generateFinancialReport({
    required List<dynamic> transactions,
    required String reportType,
    required Map<String, dynamic> store,
    required String planId,
    required String templatePreference,
    pw.ImageProvider? preloadedLogo, // Added for speed
  }) async {
    final pdf = await _initDocument();
    final logo = preloadedLogo ?? await _fetchLogo(store['logoUrl']);
    final style = _getStyle(planId, templatePreference);
    double total = 0;
    final List<List<String>> tableData = transactions.map<List<String>>((t) {
      total += double.tryParse((t['amount'] ?? 0).toString()) ?? 0;
      String dateStr = 'N/A';
      try {
        if (t['createdAt'] != null)
          dateStr = DateFormat('yyyy-MM-dd')
              .format(DateTime.parse(t['createdAt'].toString()));
      } catch (_) {}
      return [
        dateStr,
        (t['description'] ?? t['category'] ?? 'N/A').toString(),
        (t['category'] ?? 'General').toString(),
        _formatCurrency(t['amount'], (t['currency'] ?? 'USD').toString()),
      ];
    }).toList();
    pdf.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: style == PdfStyle.defaultStyle
            ? const pw.EdgeInsets.all(40)
            : pw.EdgeInsets.zero,
        build: (context) {
          return pw.Column(children: [
            PdfComponents.buildHeader(
                style: style,
                title: '$reportType REPORT',
                store: store,
                logo: logo),
            pw.Expanded(
                child: pw.Padding(
                    padding: const pw.EdgeInsets.all(40),
                    child: pw.Column(children: [
                      pw.Container(
                          padding: const pw.EdgeInsets.all(10),
                          decoration: pw.BoxDecoration(
                              border:
                                  pw.Border.all(color: PdfColorsExt.gray200)),
                          child: pw.Row(
                              mainAxisAlignment:
                                  pw.MainAxisAlignment.spaceBetween,
                              children: [
                                pw.Text("Total $reportType",
                                    style: pw.TextStyle(
                                        fontWeight: pw.FontWeight.bold)),
                                pw.Text(_formatCurrency(total, "USD"),
                                    style: pw.TextStyle(
                                        fontWeight: pw.FontWeight.bold,
                                        fontSize: 16,
                                        color: PdfColorsExt.modernBlue)),
                              ])),
                      pw.SizedBox(height: 20),
                      PdfComponents.buildTable(
                          style: style,
                          headers: ['DATE', 'DESC', 'CATEGORY', 'AMOUNT'],
                          data: tableData,
                          alignment: {
                            0: pw.Alignment.centerLeft,
                            1: pw.Alignment.centerLeft,
                            2: pw.Alignment.center,
                            3: pw.Alignment.centerRight
                          }),
                    ]))),
            PdfComponents.buildFooter(
                style: style, storeName: (store['storeName'] ?? '').toString()),
          ]);
        }));
    return pdf.save();
  }

  static Future<Uint8List> generateBusinessSummary({
    required Map<String, dynamic> kpis,
    required Map<String, dynamic> store,
    required String planId,
    required String templatePreference,
    pw.ImageProvider? preloadedLogo, // Added for speed
  }) async {
    final pdf = await _initDocument();
    final logo = preloadedLogo ?? await _fetchLogo(store['logoUrl']);
    final style = _getStyle(planId, templatePreference);
    final List<Map<String, String>> kpiList = [
      {
        'title': 'Total Sales',
        'value': _formatCurrency(kpis['totalSales'], 'USD')
      },
      {
        'title': 'Net Profit',
        'value': _formatCurrency(kpis['netProfit'], 'USD')
      },
      {
        'title': 'Total Expenses',
        'value': _formatCurrency(kpis['totalExpenses'], 'USD')
      },
      {
        'title': 'Debts Owed',
        'value': _formatCurrency(kpis['totalDebts'], 'USD')
      },
    ];
    pdf.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: style == PdfStyle.defaultStyle
            ? const pw.EdgeInsets.all(40)
            : pw.EdgeInsets.zero,
        build: (context) {
          return pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                PdfComponents.buildHeader(
                    style: style,
                    title: 'BUSINESS SUMMARY',
                    store: store,
                    logo: logo,
                    subTitle: 'Overview Report'),
                pw.Padding(
                    padding: const pw.EdgeInsets.all(40),
                    child: pw.Column(
                        crossAxisAlignment: pw.CrossAxisAlignment.start,
                        children: [
                          pw.Text("Key Performance Indicators",
                              style: PdfStyles.h2()),
                          pw.SizedBox(height: 10),
                          pw.Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: kpiList.map((k) {
                                return pw.Container(
                                    width: 220,
                                    padding: const pw.EdgeInsets.all(15),
                                    decoration: pw.BoxDecoration(
                                      border: pw.Border.all(
                                          color: PdfColorsExt.gray200),
                                      color: PdfColorsExt.gray200,
                                    ),
                                    child: pw.Column(
                                        crossAxisAlignment:
                                            pw.CrossAxisAlignment.start,
                                        children: [
                                          pw.Text(k['title'] ?? '',
                                              style: const pw.TextStyle(
                                                  fontSize: 10,
                                                  color: PdfColorsExt.gray600)),
                                          pw.SizedBox(height: 5),
                                          pw.Text(k['value'] ?? '',
                                              style: pw.TextStyle(
                                                  fontSize: 18,
                                                  fontWeight:
                                                      pw.FontWeight.bold,
                                                  color:
                                                      PdfColorsExt.modernBlue)),
                                        ]));
                              }).toList()),
                          pw.SizedBox(height: 40),
                          pw.Text("Notes", style: PdfStyles.h2()),
                          pw.Paragraph(
                              text:
                                  "This report combines financial data and inventory status."),
                        ])),
                pw.Spacer(),
                PdfComponents.buildFooter(
                    style: style,
                    storeName: (store['storeName'] ?? '').toString()),
              ]);
        }));
    return pdf.save();
  }
}
