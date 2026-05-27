// Flutter widget tests for FamCARE Scheduler
// These test UI state transitions driven by Riverpod providers.

import 'package:famcare_scheduler/main.dart';
import 'package:famcare_scheduler/providers/providers.dart';
import 'package:famcare_scheduler/models/models.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // -------------------------------------------------------------------------
  // CartNotifier unit tests
  // -------------------------------------------------------------------------
  group('CartNotifier', () {
    late ProviderContainer container;

    setUp(() {
      container = ProviderContainer();
    });

    tearDown(() => container.dispose());

    CartItem makeItem({
      String caregiverId = 'cg-1',
      String startHour = '09',
    }) =>
        CartItem(
          serviceId: 'svc-1',
          serviceName: 'Test Service',
          caregiverId: caregiverId,
          caregiverName: 'Dr. Test',
          patientId: 'pt-1',
          startTime: DateTime.parse('2024-06-01T$startHour:00:00Z'),
          durationMinutes: 60,
          price: 800.0,
        );

    test('starts empty', () {
      expect(container.read(cartProvider), isEmpty);
    });

    test('addItem adds a new item', () {
      container.read(cartProvider.notifier).addItem(makeItem());
      expect(container.read(cartProvider).length, 1);
    });

    test('addItem ignores duplicate (same caregiver + start_time)', () {
      final item = makeItem();
      container.read(cartProvider.notifier).addItem(item);
      container.read(cartProvider.notifier).addItem(item); // duplicate
      expect(container.read(cartProvider).length, 1);
    });

    test('addItem allows different start_time for same caregiver', () {
      container.read(cartProvider.notifier).addItem(makeItem(startHour: '09'));
      container.read(cartProvider.notifier).addItem(makeItem(startHour: '11'));
      expect(container.read(cartProvider).length, 2);
    });

    test('removeItem removes correct index', () {
      container.read(cartProvider.notifier).addItem(makeItem(startHour: '09'));
      container.read(cartProvider.notifier).addItem(makeItem(startHour: '11'));
      container.read(cartProvider.notifier).removeItem(0);
      final cart = container.read(cartProvider);
      expect(cart.length, 1);
      expect(cart[0].startTime.hour, 11);
    });

    test('clear empties the cart', () {
      container.read(cartProvider.notifier).addItem(makeItem());
      container.read(cartProvider.notifier).clear();
      expect(container.read(cartProvider), isEmpty);
    });

    test('totalPrice sums all item prices', () {
      container.read(cartProvider.notifier).addItem(makeItem());
      container.read(cartProvider.notifier).addItem(
            makeItem(caregiverId: 'cg-2', startHour: '11'),
          );
      expect(container.read(cartProvider.notifier).totalPrice, 1600.0);
    });
  });

  // -------------------------------------------------------------------------
  // Widget smoke test
  // -------------------------------------------------------------------------
  testWidgets('App renders slot selection screen', (tester) async {
    await tester.pumpWidget(const ProviderScope(child: FamCareApp()));
    await tester.pump();
    expect(find.text('FamCARE Scheduler'), findsOneWidget);
    expect(find.text('Select a service to view available slots'), findsOneWidget);
  });
}
