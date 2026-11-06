/// A single recorded delivery.
///
/// Money is stored as integer centavos (₱500.00 == 50000) to avoid
/// floating-point rounding errors. The delivery amount and the delivery fee
/// are always kept separate; [total] is derived and never stored.
class Delivery {
  const Delivery({
    this.id,
    required this.location,
    required this.deliveryAmount,
    required this.deliveryFee,
    required this.deliveryDate,
    required this.createdAt,
    required this.updatedAt,
    this.notes,
  });

  /// Creates a new, unsaved delivery. The delivery date is captured once,
  /// here, and never recalculated afterwards.
  factory Delivery.create({
    required String location,
    required int deliveryAmount,
    required int deliveryFee,
    String? notes,
    DateTime? now,
  }) {
    final timestamp = now ?? DateTime.now();
    final millis = timestamp.millisecondsSinceEpoch;
    return Delivery(
      location: location.trim(),
      deliveryAmount: deliveryAmount,
      deliveryFee: deliveryFee,
      deliveryDate: timestamp.toIso8601String(),
      createdAt: millis,
      updatedAt: millis,
      notes: cleanNotes(notes),
    );
  }

  factory Delivery.fromMap(Map<String, Object?> map) {
    return Delivery(
      id: (map['id'] as num?)?.toInt(),
      location: map['location'] as String,
      deliveryAmount: (map['delivery_amount'] as num).toInt(),
      deliveryFee: (map['delivery_fee'] as num).toInt(),
      deliveryDate: map['delivery_date'] as String,
      createdAt: (map['created_at'] as num).toInt(),
      updatedAt: (map['updated_at'] as num).toInt(),
      notes: map['notes'] as String?,
    );
  }

  final int? id;
  final String location;

  /// Delivery amount in centavos.
  final int deliveryAmount;

  /// Delivery fee in centavos.
  final int deliveryFee;

  /// Local ISO-8601 timestamp captured when the delivery was first saved.
  final String deliveryDate;

  /// Milliseconds since epoch.
  final int createdAt;
  final int updatedAt;
  final String? notes;

  /// Combined total in centavos (amount + fee). Calculated, never stored.
  int get total => deliveryAmount + deliveryFee;

  DateTime get date => DateTime.parse(deliveryDate);

  /// Returns a copy with editable fields replaced. [deliveryDate] and
  /// [createdAt] are deliberately not editable so history never shifts.
  Delivery copyWith({
    int? id,
    String? location,
    int? deliveryAmount,
    int? deliveryFee,
    int? updatedAt,
    String? notes,
    bool clearNotes = false,
  }) {
    return Delivery(
      id: id ?? this.id,
      location: location?.trim() ?? this.location,
      deliveryAmount: deliveryAmount ?? this.deliveryAmount,
      deliveryFee: deliveryFee ?? this.deliveryFee,
      deliveryDate: deliveryDate,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      notes: clearNotes ? null : cleanNotes(notes) ?? this.notes,
    );
  }

  Map<String, Object?> toMap() => {
        'id': id,
        'location': location,
        'delivery_amount': deliveryAmount,
        'delivery_fee': deliveryFee,
        'delivery_date': deliveryDate,
        'created_at': createdAt,
        'updated_at': updatedAt,
        'notes': notes,
      };

  static String? cleanNotes(String? value) {
    final trimmed = value?.trim();
    return (trimmed == null || trimmed.isEmpty) ? null : trimmed;
  }

  @override
  bool operator ==(Object other) =>
      other is Delivery &&
      other.id == id &&
      other.location == location &&
      other.deliveryAmount == deliveryAmount &&
      other.deliveryFee == deliveryFee &&
      other.deliveryDate == deliveryDate &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt &&
      other.notes == notes;

  @override
  int get hashCode => Object.hash(id, location, deliveryAmount, deliveryFee,
      deliveryDate, createdAt, updatedAt, notes);
}

/// Aggregated totals for a set of deliveries, all in centavos.
class DeliveryTotals {
  const DeliveryTotals({
    required this.count,
    required this.amount,
    required this.fee,
  });

  factory DeliveryTotals.fromList(Iterable<Delivery> deliveries) {
    var count = 0;
    var amount = 0;
    var fee = 0;
    for (final d in deliveries) {
      count++;
      amount += d.deliveryAmount;
      fee += d.deliveryFee;
    }
    return DeliveryTotals(count: count, amount: amount, fee: fee);
  }

  static const empty = DeliveryTotals(count: 0, amount: 0, fee: 0);

  final int count;

  /// Sum of delivery amounts.
  final int amount;

  /// Sum of delivery fees.
  final int fee;

  /// Grand total collected (amount + fee).
  int get total => amount + fee;
}

/// Totals for one calendar day.
class DailyTotals {
  const DailyTotals({required this.day, required this.totals});

  final DateTime day;
  final DeliveryTotals totals;
}
