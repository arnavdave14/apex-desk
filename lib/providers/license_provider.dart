import 'package:flutter_riverpod/legacy.dart';
import '../services/license_service.dart';

class LicenseState {
  final bool isChecking;
  final LicenseValidationResult? validationResult;

  const LicenseState({
    this.isChecking = true,
    this.validationResult,
  });

  bool get isActivated => validationResult?.isValid ?? false;

  LicenseState copyWith({
    bool? isChecking,
    LicenseValidationResult? validationResult,
  }) {
    return LicenseState(
      isChecking: isChecking ?? this.isChecking,
      validationResult: validationResult ?? this.validationResult,
    );
  }
}

class LicenseNotifier extends StateNotifier<LicenseState> {
  LicenseNotifier() : super(const LicenseState()) {
    checkLicense();
  }

  Future<LicenseValidationResult> checkLicense() async {
    state = state.copyWith(isChecking: true);
    final result = await LicenseService.instance.checkCurrentLicense();
    state = state.copyWith(isChecking: false, validationResult: result);
    return result;
  }

  Future<LicenseValidationResult> activateKey(String keyText) async {
    state = state.copyWith(isChecking: true);
    final result = await LicenseService.instance.activateLicenseKey(keyText);
    state = state.copyWith(isChecking: false, validationResult: result);
    return result;
  }

  Future<LicenseValidationResult> deactivate() async {
    try {
      final result = await LicenseService.instance.deactivateLicense();
      state = state.copyWith(isChecking: false, validationResult: result);
      return result;
    } catch (e) {
      // On failure, preserve existing state cleanly
      rethrow;
    }
  }
}

final licenseProvider =
    StateNotifierProvider<LicenseNotifier, LicenseState>((ref) {
  return LicenseNotifier();
});
