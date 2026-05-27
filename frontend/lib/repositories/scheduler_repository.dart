import 'package:dio/dio.dart';
import '../models/models.dart';

/// Repository for slot and booking API calls.
/// All network errors are caught and re-thrown as typed exceptions.
class SchedulerRepository {
  final Dio _dio;

  SchedulerRepository(this._dio);

  /// GET /services
  Future<List<ServiceModel>> getServices() async {
    try {
      final response = await _dio.get('/services');
      final services = (response.data as List)
          .map((s) => ServiceModel.fromJson(s as Map<String, dynamic>))
          .toList();
      return services;
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  /// GET /slots/available?service_id=&date=&caregiver_id=
  Future<List<SlotModel>> getAvailableSlots({
    required String serviceId,
    required DateTime date,
    String? caregiverId,
  }) async {
    try {
      final params = <String, dynamic>{
        'service_id': serviceId,
        'date': '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
      };
      if (caregiverId != null) params['caregiver_id'] = caregiverId;

      final response = await _dio.get('/slots/available', queryParameters: params);
      final slots = (response.data['available_slots'] as List)
          .map((s) => SlotModel.fromJson(s as Map<String, dynamic>))
          .toList();
      return slots;
    } on DioException catch (e) {
      throw _mapDioError(e);
    }
  }

  /// POST /cart/checkout
  Future<CheckoutResult> checkout(List<CartItem> items) async {
    try {
      final response = await _dio.post(
        '/cart/checkout',
        data: {'items': items.map((i) => i.toJson()).toList()},
      );

      final data = response.data as Map<String, dynamic>;
      if (data['success'] == true) {
        return CheckoutSuccess(
          bookings: (data['bookings'] as List)
              .map((b) => BookingResult.fromJson(b as Map<String, dynamic>))
              .toList(),
          totalPrice: parseDouble(data['total_price']),
        );
      }

      // Should not happen if server is correct (409 triggers catch)
      return CheckoutFailure(
        conflictType: 'unknown',
        reason: 'Unexpected response from server',
      );
    } on DioException catch (e) {
      if (e.response?.statusCode == 409) {
        final data = e.response!.data as Map<String, dynamic>;
        final failed = data['failed_item'] as Map<String, dynamic>;
        return CheckoutFailure(
          conflictType: failed['conflict_type'] as String? ?? 'unknown',
          reason: failed['reason'] as String? ?? 'Conflict detected',
          startTime: failed['start_time'] as String?,
        );
      }
      throw _mapDioError(e);
    }
  }

  Exception _mapDioError(DioException e) {
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return Exception('Server timeout — please check your connection');
    }
    if (e.response?.statusCode == 404) {
      return Exception('Resource not found: ${e.response?.data}');
    }
    return Exception('Network error: ${e.message}');
  }
}
