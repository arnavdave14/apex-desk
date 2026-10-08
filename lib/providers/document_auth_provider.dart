import 'package:flutter_riverpod/legacy.dart';
import '../services/document_auth_service.dart';

class DocumentAuthState {
  final bool isAuthenticated;
  final bool isChecking;
  final bool isLoading;
  final String? errorMessage;

  const DocumentAuthState({
    this.isAuthenticated = false,
    this.isChecking = true,
    this.isLoading = false,
    this.errorMessage,
  });

  DocumentAuthState copyWith({
    bool? isAuthenticated,
    bool? isChecking,
    bool? isLoading,
    String? errorMessage,
  }) {
    return DocumentAuthState(
      isAuthenticated: isAuthenticated ?? this.isAuthenticated,
      isChecking: isChecking ?? this.isChecking,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: errorMessage,
    );
  }
}

class DocumentAuthNotifier extends StateNotifier<DocumentAuthState> {
  DocumentAuthNotifier() : super(const DocumentAuthState(isChecking: true)) {
    checkSavedSession();
  }

  Future<bool> checkSavedSession() async {
    state = state.copyWith(isChecking: true);
    final isValid = await DocumentAuthService.instance.hasValidSession();
    state = state.copyWith(
      isAuthenticated: isValid,
      isChecking: false,
    );
    return isValid;
  }

  Future<bool> login(String userId, String password) async {
    state = state.copyWith(isLoading: true, errorMessage: null);
    final success = await DocumentAuthService.instance.verifyCredentials(userId, password);
    if (success) {
      await DocumentAuthService.instance.saveSession(userId);
      state = state.copyWith(
        isAuthenticated: true,
        isChecking: false,
        isLoading: false,
        errorMessage: null,
      );
      return true;
    } else {
      state = state.copyWith(
        isAuthenticated: false,
        isChecking: false,
        isLoading: false,
        errorMessage: 'Invalid User ID or password.',
      );
      return false;
    }
  }

  Future<void> logout() async {
    await DocumentAuthService.instance.clearSession();
    state = const DocumentAuthState(isAuthenticated: false, isChecking: false);
  }

  void clearError() {
    if (state.errorMessage != null) {
      state = state.copyWith(errorMessage: null);
    }
  }

  Future<bool> updatePassword(String newPassword) async {
    final success = await DocumentAuthService.instance.updatePassword(newPassword);
    if (success && !state.isAuthenticated) {
      await DocumentAuthService.instance.clearSession();
    }
    return success;
  }
}

final documentAuthProvider =
    StateNotifierProvider<DocumentAuthNotifier, DocumentAuthState>((ref) {
  return DocumentAuthNotifier();
});
