import 'package:flutter_riverpod/legacy.dart' show StateProvider;
import 'package:safaeh/safaeh.dart';

/// In-memory visual override for onboarding/auth QA. Production preferences
/// remain host-owned; this provider is only read by debug surfaces.
final debugOnboardingDesignProvider = StateProvider<SafaehOnboardingDesign>(
  (ref) => SafaehOnboardingDesign.zen,
);
