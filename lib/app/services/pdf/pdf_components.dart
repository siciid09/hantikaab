import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'pdf_theme.dart';

enum PdfStyle { defaultStyle, modern, premium }

class PdfComponents {
  // --- 1. CIRCULAR LOGO HELPER ---
  static pw.Widget _buildLogo(pw.ImageProvider? logo, {double size = 50}) {
    if (logo != null) {
      return pw.ClipOval(
        child: pw.Image(logo, width: size, height: size, fit: pw.BoxFit.cover),
      );
    }
    // Fallback: Circle with Letter
    return pw.Container(
      width: size,
      height: size,
      decoration: const pw.BoxDecoration(
        color: PdfColorsExt.gray200,
        shape: pw.BoxShape.circle,
      ),
      child: pw.Center(
        child: pw.Text("S",
            style: pw.TextStyle(
                fontSize: size / 2,
                fontWeight: pw.FontWeight.bold,
                color: PdfColorsExt.gray600)),
      ),
    );
  }

  // --- 2. HEADER BUILDER ---
  static pw.Widget buildHeader({
    required PdfStyle style,
    required String title,
    required Map<String, dynamic> store,
    pw.ImageProvider? logo,
    String? invoiceNumber,
    String? invoiceDate,
    String? subTitle,
  }) {
    final storeName =
        (store['storeName'] ?? store['name'] ?? 'My Store').toString();
    final address =
        (store['storeAddress'] ?? store['address'] ?? '').toString();
    final phone = (store['storePhone'] ?? store['phone'] ?? '').toString();

    // --- ADDRESS SPLITTING LOGIC ---
    // Split by comma, trim whitespace, and filter empty strings
    List<String> addressLines = address
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    // Helper: Address & Phone Block (Always Left Aligned)
    final contactInfoBlock = pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        if (phone.isNotEmpty)
          pw.Text(phone,
              style: const pw.TextStyle(
                  fontSize: 11, color: PdfColorsExt.gray600)), // Increased Size

        // Render each address part on a new line
        ...addressLines.map((line) => pw.Text(line,
            style: const pw.TextStyle(
                fontSize: 11, color: PdfColorsExt.gray600))), // Increased Size
      ],
    );

    // --- MODERN & PREMIUM STYLES ---
    if (style == PdfStyle.modern || style == PdfStyle.premium) {
      final isPremium = style == PdfStyle.premium;
      final bgColor =
          isPremium ? PdfColorsExt.premiumDark : PdfColorsExt.modernBlue;
      final titleColor =
          isPremium ? PdfColorsExt.premiumGold : PdfColorsExt.white;
      final textColor = PdfColorsExt.white;
      final accentColor =
          isPremium ? PdfColorsExt.premiumGold : PdfColorsExt.modernAccent;

      return pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          // A. Colored Header Bar
          pw.Container(
            width: double.infinity,
            padding:
                const pw.EdgeInsets.symmetric(horizontal: 30, vertical: 20),
            color: bgColor,
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                // LEFT: Logo (Circle) + Store Name
                pw.Row(
                  children: [
                    _buildLogo(logo, size: 50),
                    pw.SizedBox(width: 15),
                    pw.Text(
                      storeName,
                      style: pw.TextStyle(
                        fontSize: 18,
                        fontWeight: pw.FontWeight.bold,
                        color: textColor,
                      ),
                    ),
                  ],
                ),

                // RIGHT: Title + Invoice ID + Date
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(title.toUpperCase(),
                        style: PdfStyles.h1(color: titleColor)),
                    pw.SizedBox(height: 5),
                    if (subTitle != null)
                      pw.Text(subTitle,
                          style: pw.TextStyle(color: textColor, fontSize: 10)),
                    if (invoiceNumber != null)
                      pw.Text("Invoice #: $invoiceNumber",
                          style: pw.TextStyle(color: textColor, fontSize: 10)),
                    if (invoiceDate != null)
                      pw.Text("Date: $invoiceDate",
                          style: pw.TextStyle(color: textColor, fontSize: 10)),
                  ],
                ),
              ],
            ),
          ),

          // B. Accent Line
          pw.Container(height: 3, color: accentColor),

          // C. White Part: Contact Info (Left Aligned)
          pw.Padding(
            padding: const pw.EdgeInsets.only(left: 30, top: 15, bottom: 20),
            child: contactInfoBlock,
          ),
        ],
      );
    }

    // --- DEFAULT STYLE (No Colored Header) ---
    return pw.Column(
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            // LEFT: Logo + Name
            pw.Row(
              children: [
                _buildLogo(logo, size: 60),
                pw.SizedBox(width: 15),
                pw.Text(storeName, style: PdfStyles.h2()),
              ],
            ),

            // RIGHT: Title + Details
            pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.end,
              children: [
                pw.Text(title.toUpperCase(),
                    style: PdfStyles.h1(color: PdfColorsExt.modernBlue)),
                pw.SizedBox(height: 5),
                if (subTitle != null)
                  pw.Text(subTitle, style: const pw.TextStyle(fontSize: 12)),
                if (invoiceNumber != null)
                  pw.Text("Invoice #: $invoiceNumber",
                      style: const pw.TextStyle(fontSize: 10)),
                if (invoiceDate != null)
                  pw.Text("Date: $invoiceDate",
                      style: const pw.TextStyle(fontSize: 10)),
              ],
            )
          ],
        ),

        pw.SizedBox(height: 10),

        // LEFT: Address/Phone below
        pw.Align(
          alignment: pw.Alignment.centerLeft,
          child: contactInfoBlock,
        ),

        pw.SizedBox(height: 10),
        pw.Divider(color: PdfColorsExt.gray200),
        pw.SizedBox(height: 20),
      ],
    );
  }

  // --- 3. TABLE (Unchanged) ---
  static pw.Widget buildTable({
    required PdfStyle style,
    required List<String> headers,
    required List<List<String>> data,
    Map<int, pw.Alignment> alignment = const {},
  }) {
    PdfColor headerBg = PdfColorsExt.gray200;
    PdfColor headerText = PdfColorsExt.black;
    pw.TableBorder? border = pw.TableBorder.all(color: PdfColorsExt.gray200);

    if (style == PdfStyle.modern) {
      headerBg = PdfColorsExt.gray800;
      headerText = PdfColorsExt.white;
      border = null;
    } else if (style == PdfStyle.premium) {
      headerBg = PdfColorsExt.premiumDark;
      headerText = PdfColorsExt.premiumGold;
      border = null;
    }

    return pw.Table.fromTextArray(
      headers: headers,
      data: data,
      headerStyle: PdfStyles.tableHeader(color: headerText),
      headerDecoration: pw.BoxDecoration(color: headerBg),
      cellStyle: PdfStyles.cell(),
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      border: border,
      cellAlignments: alignment.isEmpty
          ? {
              0: pw.Alignment.centerLeft,
              1: pw.Alignment.centerRight,
              2: pw.Alignment.centerRight,
              3: pw.Alignment.centerRight,
            }
          : alignment,
      rowDecoration: const pw.BoxDecoration(
        border: pw.Border(bottom: pw.BorderSide(color: PdfColorsExt.gray200)),
      ),
    );
  }

  // --- 4. FOOTER (Hidden Link, Small Font) ---
  static pw.Widget buildFooter(
      {required PdfStyle style, required String storeName}) {
    return pw.Column(
      mainAxisAlignment: pw.MainAxisAlignment.center,
      children: [
        pw.Divider(color: PdfColorsExt.gray200),
        pw.SizedBox(height: 5),

        // Hidden Link
        pw.UrlLink(
          destination: 'https://hantikaab.hiigsitech.com',
          child: pw.Text(
            "Powered by Hantikaab",
            style: const pw.TextStyle(
              color: PdfColorsExt.gray600,
              fontSize: 8,
            ),
          ),
        ),

        // Number
        pw.Text(
          "+252 65 3227084",
          style: const pw.TextStyle(color: PdfColorsExt.gray600, fontSize: 8),
        ),
      ],
    );
  }
}
