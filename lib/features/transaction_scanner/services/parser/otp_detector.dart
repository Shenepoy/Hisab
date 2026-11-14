/// Recognises one-time-password and verification messages, which must never
/// become drafts even when they contain digits.
class OtpDetector {
  OtpDetector._();

  static final _keywords = RegExp(
    r'\bOTP\b|verification|one.time.password|security code|رمز التحقق|رمز التفعيل|كلمة المرور لمرة واحدة',
    caseSensitive: false,
  );

  static bool isOtp(String body) => _keywords.hasMatch(body);
}
