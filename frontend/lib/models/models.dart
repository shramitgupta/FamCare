/// Helper to safely parse a double from either a String or a num (e.g. FastAPI Decimal)
double parseDouble(dynamic value) {
  if (value == null) return 0.0;
  if (value is num) return value.toDouble();
  if (value is String) return double.tryParse(value) ?? 0.0;
  return 0.0;
}

/// Specialty model returned by GET /services
class ServiceModel {
  final String id;
  final String name;
  final String? description;
  final int durationMinutes;
  final double price;

  const ServiceModel({
    required this.id,
    required this.name,
    this.description,
    required this.durationMinutes,
    required this.price,
  });

  factory ServiceModel.fromJson(Map<String, dynamic> json) => ServiceModel(
        id: json['id'] as String,
        name: json['name'] as String,
        description: json['description'] as String?,
        durationMinutes: json['duration_minutes'] as int,
        price: parseDouble(json['price']),
      );
}

/// Slot model returned by GET /slots/available
class SlotModel {
  final String caregiverId;
  final String caregiverName;
  final DateTime startTime;
  final DateTime endTime;
  final String serviceId;
  final String serviceName;
  final int durationMinutes;
  final double price;

  const SlotModel({
    required this.caregiverId,
    required this.caregiverName,
    required this.startTime,
    required this.endTime,
    required this.serviceId,
    required this.serviceName,
    required this.durationMinutes,
    required this.price,
  });

  factory SlotModel.fromJson(Map<String, dynamic> json) => SlotModel(
        caregiverId: json['caregiver_id'] as String,
        caregiverName: json['caregiver_name'] as String,
        startTime: DateTime.parse(json['start_time'] as String),
        endTime: DateTime.parse(json['end_time'] as String),
        serviceId: json['service_id'] as String,
        serviceName: json['service_name'] as String,
        durationMinutes: json['duration_minutes'] as int,
        price: parseDouble(json['price']),
      );
}

/// A cart item — maps directly to the API's BookingItem schema
class CartItem {
  final String serviceId;
  final String serviceName;
  final String caregiverId;
  final String caregiverName;
  final String patientId;
  final DateTime startTime;
  final int durationMinutes;
  final double price;

  const CartItem({
    required this.serviceId,
    required this.serviceName,
    required this.caregiverId,
    required this.caregiverName,
    required this.patientId,
    required this.startTime,
    required this.durationMinutes,
    required this.price,
  });

  Map<String, dynamic> toJson() => {
        'service_id': serviceId,
        'caregiver_id': caregiverId,
        'patient_id': patientId,
        'date': startTime.toIso8601String().split('T')[0],
        'start_time': startTime.toUtc().toIso8601String(),
      };
}

/// Booking result from a successful checkout
class BookingResult {
  final String bookingId;
  final String serviceId;
  final String serviceName;
  final String caregiverId;
  final String caregiverName;
  final DateTime startTime;
  final DateTime endTime;
  final double price;

  const BookingResult({
    required this.bookingId,
    required this.serviceId,
    required this.serviceName,
    required this.caregiverId,
    required this.caregiverName,
    required this.startTime,
    required this.endTime,
    required this.price,
  });

  factory BookingResult.fromJson(Map<String, dynamic> json) => BookingResult(
        bookingId: json['booking_id'] as String,
        serviceId: json['service_id'] as String,
        serviceName: json['service_name'] as String,
        caregiverId: json['caregiver_id'] as String,
        caregiverName: json['caregiver_name'] as String,
        startTime: DateTime.parse(json['start_time'] as String),
        endTime: DateTime.parse(json['end_time'] as String),
        price: parseDouble(json['price']),
      );
}

/// Sealed result for checkout — either success or failure
sealed class CheckoutResult {}

class CheckoutSuccess extends CheckoutResult {
  final List<BookingResult> bookings;
  final double totalPrice;
  CheckoutSuccess({required this.bookings, required this.totalPrice});
}

class CheckoutFailure extends CheckoutResult {
  final String conflictType;
  final String reason;
  final String? startTime;
  CheckoutFailure({
    required this.conflictType,
    required this.reason,
    this.startTime,
  });
}

