import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

class PdfColorsExt {
  // Common
  static const white = PdfColors.white;
  static const black = PdfColors.black;
  static const gray200 = PdfColor.fromInt(0xFFE5E7EB);
  static const gray600 = PdfColor.fromInt(0xFF4B5563);
  static const gray800 = PdfColor.fromInt(0xFF1F2937);

  // Modern Theme (Matches web: #0B61FF)
  static const modernBlue = PdfColor.fromInt(0xFF0B61FF);
  static const modernAccent = PdfColor.fromInt(0xFF93C5FD);

  // Premium Theme (Matches web: #06265E & #D6A94A)
  static const premiumDark = PdfColor.fromInt(0xFF06265E);
  static const premiumGold = PdfColor.fromInt(0xFFD6A94A);
}

class PdfStyles {
  static pw.TextStyle h1({PdfColor color = PdfColorsExt.black}) =>
      pw.TextStyle(fontSize: 24, fontWeight: pw.FontWeight.bold, color: color);

  static pw.TextStyle h2({PdfColor color = PdfColorsExt.black}) =>
      pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold, color: color);

  static pw.TextStyle tableHeader({PdfColor color = PdfColorsExt.black}) =>
      pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold, color: color);

  static pw.TextStyle cell() => const pw.TextStyle(fontSize: 10);
}
