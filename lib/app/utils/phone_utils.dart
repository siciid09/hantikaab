// File: lib/app/utils/phone_utils.dart

class PhoneUtils {
  static String normalize(String input) {
    // 1. Remove extra characters
    String cleaned = input.replaceAll(RegExp(r'[\s\-\(\)]'), '');

    // 2. Fix prefixes (00252, +252, 063)
    if (cleaned.startsWith('00')) cleaned = cleaned.substring(2);
    if (cleaned.startsWith('+')) cleaned = cleaned.substring(1);
    if (cleaned.startsWith('0')) cleaned = cleaned.substring(1);

    // 3. Default to Somalia (252) if missing
    if (cleaned.isNotEmpty && !cleaned.startsWith('252')) {
      cleaned = '252$cleaned';
    }

    // 4. Return with + for Firebase
    return '+$cleaned';
  }

  // Creates the "Fake Email" so password login works on Web/App
  static String makeEmail(String phone) {
    String cleanPhone = normalize(phone).replaceAll('+', '');
    return '$cleanPhone@hantikaab.app';
  }
}
