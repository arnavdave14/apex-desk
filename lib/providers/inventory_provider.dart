import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/inventory_model.dart';

class AdminInventoryNotifier extends AsyncNotifier<List<InventoryModel>> {
  @override
  Future<List<InventoryModel>> build() async {
    return [];
  }

  Future<void> addItem(InventoryModel item) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final currentList = state.value ?? [];
      final newItem = item.copyWith(id: DateTime.now().millisecondsSinceEpoch.toString());
      return [...currentList, newItem];
    });
  }

  Future<void> updateItem(InventoryModel item) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final currentList = state.value ?? [];
      return currentList.map((e) => e.id == item.id ? item : e).toList();
    });
  }

  Future<void> deleteItem(String id) async {
    state = const AsyncValue.loading();
    state = await AsyncValue.guard(() async {
      final currentList = state.value ?? [];
      return currentList.where((e) => e.id != id).toList();
    });
  }
}

final adminInventoryProvider = AsyncNotifierProvider<AdminInventoryNotifier, List<InventoryModel>>(() {
  return AdminInventoryNotifier();
});
