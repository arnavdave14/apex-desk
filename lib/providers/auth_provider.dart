import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart'
    show StateNotifier, StateNotifierProvider;
import '../services/auth_service.dart';
import '../models/user_model.dart';

final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService();
});

final authStateProvider = StreamProvider<UserModel?>((ref) {
  final authService = ref.watch(authServiceProvider);
  return authService.authStateChanges;
});

final currentUserProvider =
    StateNotifierProvider<CurrentUserNotifier, AsyncValue<UserModel?>>((ref) {
      return CurrentUserNotifier(ref.watch(authServiceProvider));
    });

class CurrentUserNotifier extends StateNotifier<AsyncValue<UserModel?>> {
  final AuthService _authService;
  StreamSubscription<UserModel?>? _streamSubscription;
  Timer? _syncTimer;

  CurrentUserNotifier(this._authService) : super(const AsyncValue.loading()) {
    _streamSubscription = _authService.authStateChanges.listen((user) {
      final current = state.asData?.value;
      if (current == null || current != user) {
        state = AsyncValue.data(user);
      }
      if (user != null) {
        _startAutoSync();
      } else {
        _stopAutoSync();
      }
    });
    fetchCurrentUser();
  }

  void _startAutoSync() {
    _syncTimer?.cancel();
    _syncTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      fetchCurrentUser(silent: true);
    });
  }

  void _stopAutoSync() {
    _syncTimer?.cancel();
    _syncTimer = null;
  }

  @override
  void dispose() {
    _stopAutoSync();
    _streamSubscription?.cancel();
    super.dispose();
  }

  void updateUserLocally(UserModel user) {
    state = AsyncValue.data(user);
  }

  Future<UserModel?> fetchCurrentUser({bool silent = false}) async {
    try {
      if (!silent && state.asData?.value == null) {
        state = const AsyncValue.loading();
      }
      final user = await _authService.getUserDetails('');
      if (user != null) {
        final current = state.asData?.value;
        if (current == null || current != user) {
          state = AsyncValue.data(user);
        }
        if (_syncTimer == null) {
          _startAutoSync();
        }
      } else {
        if (!silent) {
          state = const AsyncValue.data(null);
        }
      }
      return user;
    } catch (e, st) {
      if (!silent) {
        state = AsyncValue.error(e, st);
      }
      return null;
    }
  }

  Future<void> fetchUser(String uid) async {
    try {
      state = const AsyncValue.loading();
      final user = await _authService.getUserDetails(uid);
      state = AsyncValue.data(user);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  // The actual authentication completion happens in verifyOtp
  Future<UserModel> verifyOtp(String email, String otp, [bool? isAdmin]) async {
    try {
      state = const AsyncValue.loading();
      final user = await _authService.verifyOtp(email, otp, isAdmin);
      state = AsyncValue.data(user);
      _startAutoSync();
      return user;
    } catch (e, st) {
      state = AsyncValue.error(e, st);
      rethrow;
    }
  }

  Future<void> logout() async {
    _stopAutoSync();
    await _authService.logout();
    state = const AsyncValue.data(null);
  }

  void setMockUser(UserModel user) {
    state = AsyncValue.data(user);
  }
}
