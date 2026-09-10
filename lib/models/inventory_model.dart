class InventoryModel {
  final String id;
  final String name;
  final String category;
  final int quantity;
  final String status;
  final String? assignedTo;
  final DateTime purchaseDate;
  final double? cost;

  InventoryModel({
    required this.id,
    required this.name,
    required this.category,
    required this.quantity,
    required this.status,
    this.assignedTo,
    required this.purchaseDate,
    this.cost,
  });

  InventoryModel copyWith({
    String? id,
    String? name,
    String? category,
    int? quantity,
    String? status,
    String? assignedTo,
    DateTime? purchaseDate,
    double? cost,
  }) {
    return InventoryModel(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      quantity: quantity ?? this.quantity,
      status: status ?? this.status,
      assignedTo: assignedTo ?? this.assignedTo,
      purchaseDate: purchaseDate ?? this.purchaseDate,
      cost: cost ?? this.cost,
    );
  }
}
