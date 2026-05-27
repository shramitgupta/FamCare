import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/api_client.dart';
import '../models/models.dart';
import '../repositories/scheduler_repository.dart';

// ---------------------------------------------------------------------------
// Infrastructure providers
// ---------------------------------------------------------------------------

/// Dio client — singleton, created once
final dioProvider = Provider((ref) => createDioClient());

/// Repository — depends on Dio
final schedulerRepositoryProvider = Provider(
  (ref) => SchedulerRepository(ref.read(dioProvider)),
);

// ---------------------------------------------------------------------------
// Cart state
// ---------------------------------------------------------------------------

/// Notifier managing the cart — list of CartItem
class CartNotifier extends Notifier<List<CartItem>> {
  @override
  List<CartItem> build() => [];

  void addItem(CartItem item) {
    // Prevent duplicate: same caregiver + same start_time
    final isDuplicate = state.any(
      (e) =>
          e.caregiverId == item.caregiverId &&
          e.startTime == item.startTime,
    );
    if (!isDuplicate) {
      state = [...state, item];
    }
  }

  void removeItem(int index) {
    final updated = [...state];
    updated.removeAt(index);
    state = updated;
  }

  void clear() => state = [];

  double get totalPrice =>
      state.fold(0.0, (sum, item) => sum + item.price);
}

final cartProvider = NotifierProvider<CartNotifier, List<CartItem>>(
  CartNotifier.new,
);

// ---------------------------------------------------------------------------
// Slot availability state
// ---------------------------------------------------------------------------

/// Async provider for bookable specialties / services list
final servicesProvider = FutureProvider<List<ServiceModel>>(
  (ref) async {
    final repo = ref.read(schedulerRepositoryProvider);
    return repo.getServices();
  },
);

/// Async provider for available slots — re-fetches when params change
final availableSlotsProvider = FutureProvider.family<List<SlotModel>, SlotQuery>(
  (ref, query) async {
    final repo = ref.read(schedulerRepositoryProvider);
    return repo.getAvailableSlots(
      serviceId: query.serviceId,
      date: query.date,
      caregiverId: query.caregiverId,
    );
  },
);

/// Query params for slot lookup
class SlotQuery {
  final String serviceId;
  final DateTime date;
  final String? caregiverId;

  const SlotQuery({
    required this.serviceId,
    required this.date,
    this.caregiverId,
  });

  @override
  bool operator ==(Object other) =>
      other is SlotQuery &&
      serviceId == other.serviceId &&
      date == other.date &&
      caregiverId == other.caregiverId;

  @override
  int get hashCode => Object.hash(serviceId, date, caregiverId);
}

// ---------------------------------------------------------------------------
// Checkout state
// ---------------------------------------------------------------------------

/// State for the checkout operation
sealed class CheckoutState {}

class CheckoutIdle extends CheckoutState {}

class CheckoutLoading extends CheckoutState {}

class CheckoutDone extends CheckoutState {
  final CheckoutResult result;
  CheckoutDone(this.result);
}

/// Notifier managing checkout lifecycle
class CheckoutNotifier extends Notifier<CheckoutState> {
  @override
  CheckoutState build() => CheckoutIdle();

  Future<void> checkout() async {
    final cart = ref.read(cartProvider);
    if (cart.isEmpty) return;

    state = CheckoutLoading();

    try {
      final repo = ref.read(schedulerRepositoryProvider);
      final result = await repo.checkout(cart);
      state = CheckoutDone(result);

      // Clear cart only on full success
      if (result is CheckoutSuccess) {
        ref.read(cartProvider.notifier).clear();
      }
    } catch (e) {
      state = CheckoutDone(
        CheckoutFailure(
          conflictType: 'network',
          reason: e.toString(),
        ),
      );
    }
  }

  void reset() => state = CheckoutIdle();
}

final checkoutProvider =
    NotifierProvider<CheckoutNotifier, CheckoutState>(CheckoutNotifier.new);
