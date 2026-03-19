// lib/app/services/pdf_invoice_service.dart
import 'dart:typed_data';
import 'package:flutter/services.dart' show rootBundle;
import 'package:hantikaab/app/models/sale_transaction.dart';
import 'package:hantikaab/app/screens/invoices.dart'
    show Invoice; // <-- FIX: Only import Invoice from here
import 'package:hantikaab/app/screens/settings.dart';
import 'package:hantikaab/app/screens/models/appmodel.dart'
    show Sale, LineItem; // <-- FIX: Explicitly import Sale and LineItem
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:hantikaab/app/models/sale_transaction.dart'; // Keep this
import 'package:hantikaab/app/screens/models/appmodel.dart'
    show Sale, Invoice, LineItem; // <-- FIX
import 'package:pdf/widgets.dart' as pw;
import 'package:http/http.dart' as http;

class PdfInvoiceService {
  final Sale sale;
  final Invoice? invoice;
  final Map<String, dynamic> storeDetails;
  final StoreSettings settings;

  PdfInvoiceService({
    required this.sale,
    this.invoice,
    required this.storeDetails,
    required this.settings,
  });

  Future<Uint8List> generatePdf() async {
    // Load fonts
    final poppins = await pw.Font.ttf(
        await rootBundle.load("assets/fonts/Poppins-Regular.ttf"));
    final poppinsBold = await pw.Font.ttf(
        await rootBundle.load("assets/fonts/Poppins-Bold.ttf"));
    final theme = pw.ThemeData.withFont(base: poppins, bold: poppinsBold);

    // Fetch logo from URL provided in settings
    pw.ImageProvider? logoImage;
    if (settings.logoUrl != null && settings.logoUrl!.isNotEmpty) {
      try {
        final response = await http.get(Uri.parse(settings.logoUrl!));
        if (response.statusCode == 200) {
          logoImage = pw.MemoryImage(response.bodyBytes);
        }
      } catch (e) {
        print("Error fetching logo for PDF: $e");
      }
    }

    // --- DYNAMIC TEMPLATE SELECTION ---
    // This switch statement chooses the PDF layout based on the user's saved preference.
    switch (settings.invoiceTemplate) {
      case 'classic':
        return _buildClassicTemplate(theme, logoImage);
      case 'modern':
        return _buildModernTemplate(theme, logoImage);
      case 'default':
      default:
        return _buildDefaultTemplate(theme, logoImage);
    }
  }

  // --- HELPER METHODS ---

  String _formatCurrency(double amount) {
    final currency = sale.currency;
    if (currency == 'USD') {
      return NumberFormat.currency(locale: 'en_US', symbol: '\$')
          .format(amount);
    } else if (currency == 'SLSH') {
      return 'SLSH ${NumberFormat('#,##0', 'en_US').format(amount)}';
    }
    return '$currency ${NumberFormat('#,##0.00', 'en_US').format(amount)}';
  }

  pw.Widget _buildLogo(pw.ImageProvider? logoImage) {
    final String companyName = storeDetails['name'] ?? 'Business';
    if (logoImage != null) {
      return pw.Image(logoImage, width: 60, height: 60, fit: pw.BoxFit.contain);
    }
    // Fallback if no logo is provided
    return pw.Container(
      width: 60,
      height: 60,
      decoration: const pw.BoxDecoration(
          color: PdfColors.blue700, shape: pw.BoxShape.circle),
      child: pw.Center(
        child: pw.Text(
            companyName.isNotEmpty ? companyName[0].toUpperCase() : 'B',
            style: pw.TextStyle(
                color: PdfColors.white,
                fontSize: 30,
                fontWeight: pw.FontWeight.bold)),
      ),
    );
  }

  pw.Widget _buildTotals(Sale sale) {
    return pw.SizedBox(
      width: 220,
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.end,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('Subtotal:',
                  style: const pw.TextStyle(color: PdfColors.grey700)),
              pw.Text(_formatCurrency(sale.totalAmount)),
            ],
          ),
          pw.Divider(),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('Amount Paid:',
                  style: const pw.TextStyle(color: PdfColors.grey700)),
              pw.Text(_formatCurrency(sale.amountPaid ?? 0)),
            ],
          ),
          pw.SizedBox(height: 10),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            color: PdfColor.fromHex("#0b65dd"),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Amount Due:',
                    style: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.white)),
                pw.Text(_formatCurrency(sale.debtAmount ?? 0),
                    style: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.white)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --- TEMPLATE BUILDERS ---

  Future<Uint8List> _buildDefaultTemplate(
      pw.ThemeData theme, pw.ImageProvider? logoImage) async {
    final pdf = pw.Document(theme: theme);
    final String companyName = storeDetails['name'] ?? 'Hanti-kaab Business';

    pdf.addPage(
      pw.Page(
        build: (pw.Context context) {
          return pw.Column(
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Text(companyName,
                      style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold, fontSize: 24)),
                  pw.Text('INVOICE',
                      style: pw.TextStyle(
                          fontWeight: pw.FontWeight.bold, fontSize: 24)),
                ],
              ),
              pw.Divider(thickness: 2),
              pw.SizedBox(height: 20),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('Bill To:',
                          style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                      pw.Text(sale.customerName),
                      pw.Text(sale.customerPhone ?? ''),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text(
                          'Invoice #: ${invoice?.invoiceNumber ?? sale.id.substring(0, 6)}'),
                      pw.Text(
                          'Date: ${DateFormat('yyyy-MM-dd').format(invoice?.invoiceDate.toDate() ?? sale.createdAt.toDate())}'),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 30),
              pw.Table.fromTextArray(
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                cellPadding: const pw.EdgeInsets.symmetric(vertical: 4),
                headerAlignment: pw.Alignment.centerLeft,
                cellAlignments: {
                  1: pw.Alignment.center,
                  2: pw.Alignment.centerRight,
                  3: pw.Alignment.centerRight,
                },
                border: const pw.TableBorder(
                    top: pw.BorderSide(),
                    bottom: pw.BorderSide(),
                    horizontalInside: pw.BorderSide(color: PdfColors.grey300)),
                headers: ['Item', 'Qty', 'Unit Price', 'Total'],
                data: sale.items
                    .map((item) => [
                          item.productName,
                          item.quantity.toStringAsFixed(0),
                          _formatCurrency(item.pricePerUnit),
                          _formatCurrency(item.itemTotal),
                        ])
                    .toList(),
              ),
              pw.SizedBox(height: 20),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.end,
                children: [_buildTotals(sale)],
              ),
              pw.Spacer(),
              pw.Text('Terms & Conditions',
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              pw.Text('All sales are final. Payment is due within 30 days.'),
            ],
          );
        },
      ),
    );
    return pdf.save();
  }

  Future<Uint8List> _buildModernTemplate(
      pw.ThemeData theme, pw.ImageProvider? logoImage) async {
    final pdf = pw.Document(theme: theme);
    final String companyName = storeDetails['name'] ?? 'Hanti-kaab Business';
    final String companyPhone = storeDetails['phone'] ?? 'N/A';
    final String companyAddress =
        storeDetails['address'] ?? 'Hargeisa, Somalia';

    pdf.addPage(
      pw.Page(
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      _buildLogo(logoImage),
                      pw.SizedBox(height: 12),
                      pw.Text(companyName,
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold, fontSize: 16)),
                      pw.SizedBox(height: 4),
                      pw.Text(companyAddress),
                      pw.Text(companyPhone),
                    ],
                  ),
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      pw.Text('INVOICE',
                          style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold, fontSize: 32)),
                      pw.SizedBox(height: 8),
                      pw.Text(
                          'Invoice No: #${invoice?.invoiceNumber ?? sale.id.substring(0, 6)}',
                          style: const pw.TextStyle(color: PdfColors.grey700)),
                      pw.Text(
                          'Date: ${DateFormat('dd MMMM, yyyy').format(invoice?.invoiceDate.toDate() ?? sale.createdAt.toDate())}',
                          style: const pw.TextStyle(color: PdfColors.grey700)),
                    ],
                  ),
                ],
              ),
              pw.SizedBox(height: 40),
              pw.Text('INVOICE TO:',
                  style: pw.TextStyle(
                      fontWeight: pw.FontWeight.bold,
                      color: PdfColors.grey700)),
              pw.SizedBox(height: 8),
              pw.Text(sale.customerName,
                  style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
              pw.Text(sale.customerPhone ?? ''),
              pw.SizedBox(height: 30),
              pw.Table.fromTextArray(
                headerStyle: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold, color: PdfColors.white),
                headerDecoration:
                    pw.BoxDecoration(color: PdfColor.fromHex("#0b65dd")),
                cellAlignments: {
                  0: pw.Alignment.centerLeft,
                  1: pw.Alignment.center,
                  2: pw.Alignment.centerRight,
                  3: pw.Alignment.centerRight
                },
                cellPadding:
                    const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                headers: ['DESCRIPTION', 'QTY', 'PRICE', 'TOTAL'],
                data: sale.items
                    .map((item) => [
                          item.productName,
                          item.quantity.toStringAsFixed(0),
                          _formatCurrency(item.pricePerUnit),
                          _formatCurrency(item.itemTotal),
                        ])
                    .toList(),
              ),
              pw.Divider(color: PdfColors.grey400, height: 1),
              pw.SizedBox(height: 20),
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.end,
                children: [_buildTotals(sale)],
              ),
              pw.Spacer(),
              pw.Center(
                  child: pw.Text('Thank you for your business!',
                      style: pw.TextStyle(fontWeight: pw.FontWeight.bold))),
            ],
          );
        },
      ),
    );
    return pdf.save();
  }

  Future<Uint8List> _buildClassicTemplate(
      pw.ThemeData theme, pw.ImageProvider? logoImage) async {
    final pdf = pw.Document(theme: theme);
    final String companyName = storeDetails['name'] ?? 'Hanti-kaab Business';
    final String companyPhone = storeDetails['phone'] ?? 'N/A';
    final String companyAddress =
        storeDetails['address'] ?? 'Hargeisa, Somalia';

    pdf.addPage(
      pw.Page(
        build: (pw.Context context) {
          return pw.Container(
            padding: const pw.EdgeInsets.all(16),
            decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.black, width: 2)),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Center(
                  child: pw.Column(children: [
                    pw.Text(companyName,
                        style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold, fontSize: 28)),
                    pw.Text(companyAddress),
                    pw.Text(companyPhone),
                  ]),
                ),
                pw.Divider(height: 30, thickness: 1.5),
                pw.Text('INVOICE',
                    style: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold,
                        fontSize: 20,
                        decoration: pw.TextDecoration.underline)),
                pw.SizedBox(height: 20),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text('BILL TO',
                            style:
                                pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                        pw.SizedBox(height: 4),
                        pw.Text(sale.customerName),
                        pw.Text(sale.customerPhone ?? ''),
                      ],
                    ),
                    pw.Table(
                      columnWidths: {
                        0: const pw.IntrinsicColumnWidth(),
                        1: const pw.IntrinsicColumnWidth()
                      },
                      children: [
                        pw.TableRow(children: [
                          pw.Text('Invoice #: ',
                              style:
                                  pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                          pw.Text(invoice?.invoiceNumber ??
                              sale.id.substring(0, 6)),
                        ]),
                        pw.TableRow(children: [
                          pw.Text('Date: ',
                              style:
                                  pw.TextStyle(fontWeight: pw.FontWeight.bold)),
                          pw.Text(DateFormat('yyyy-MM-dd').format(
                              invoice?.invoiceDate.toDate() ??
                                  sale.createdAt.toDate())),
                        ]),
                      ],
                    ),
                  ],
                ),
                pw.SizedBox(height: 30),
                pw.Table.fromTextArray(
                  border: pw.TableBorder.all(),
                  headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                  cellPadding: const pw.EdgeInsets.all(6),
                  headers: ['Description', 'Quantity', 'Unit Price', 'Total'],
                  data: sale.items
                      .map((item) => [
                            item.productName,
                            item.quantity.toStringAsFixed(0),
                            _formatCurrency(item.pricePerUnit),
                            _formatCurrency(item.itemTotal),
                          ])
                      .toList(),
                ),
                pw.SizedBox(height: 20),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.end,
                  children: [
                    pw.SizedBox(
                      width: 250,
                      child: pw.Column(
                        children: [
                          pw.Row(
                            mainAxisAlignment:
                                pw.MainAxisAlignment.spaceBetween,
                            children: [
                              pw.Text('Subtotal:'),
                              pw.Text(_formatCurrency(sale.totalAmount)),
                            ],
                          ),
                          pw.Row(
                            mainAxisAlignment:
                                pw.MainAxisAlignment.spaceBetween,
                            children: [
                              pw.Text('Paid:'),
                              pw.Text(_formatCurrency(sale.amountPaid ?? 0)),
                            ],
                          ),
                          pw.Divider(),
                          pw.Row(
                            mainAxisAlignment:
                                pw.MainAxisAlignment.spaceBetween,
                            children: [
                              pw.Text('AMOUNT DUE:',
                                  style: pw.TextStyle(
                                      fontWeight: pw.FontWeight.bold)),
                              pw.Text(_formatCurrency(sale.debtAmount ?? 0),
                                  style: pw.TextStyle(
                                      fontWeight: pw.FontWeight.bold)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                pw.Spacer(),
                pw.Center(
                    child: pw.Text('Thank you for your business!',
                        style: pw.TextStyle(fontWeight: pw.FontWeight.bold))),
              ],
            ),
          );
        },
      ),
    );
    return pdf.save();
  }
}
