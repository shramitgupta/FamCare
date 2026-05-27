import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../providers/providers.dart';
import '../models/models.dart';

/// Client-side validation: Checks if a cart item overlaps in schedule with any other cart item.
/// Supports both:
/// 1. Caregiver conflicts (booking the same caregiver at overlapping times).
/// 2. Patient conflicts (double-booking the patient themselves at overlapping times).
String? getCartConflictReason(CartItem currentItem, List<CartItem> allItems) {
  final currentEndTime = currentItem.startTime.add(Duration(minutes: currentItem.durationMinutes));

  for (final other in allItems) {
    if (other == currentItem) continue;

    final otherEndTime = other.startTime.add(Duration(minutes: other.durationMinutes));

    // Must be on the exact same date to overlap
    if (currentItem.startTime.year == other.startTime.year &&
        currentItem.startTime.month == other.startTime.month &&
        currentItem.startTime.day == other.startTime.day) {
      
      // Standard mathematical overlap formula: A < D && B > C
      final hasOverlap = currentItem.startTime.isBefore(otherEndTime) && currentEndTime.isAfter(other.startTime);
      if (hasOverlap) {
        final timeStr = DateFormat('hh:mm a').format(other.startTime);
        
        if (other.caregiverId == currentItem.caregiverId) {
          return 'Caregiver overlap with "${other.serviceName}" at $timeStr';
        }
        if (other.patientId == currentItem.patientId) {
          return 'Double-booked: Overlaps with your "${other.serviceName}" at $timeStr';
        }
      }
    }
  }
  return null;
}

/// Cart screen — review booked items and trigger atomic checkout with live conflict validation
class CartScreen extends ConsumerWidget {
  const CartScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    final checkoutState = ref.watch(checkoutProvider);
    final theme = Theme.of(context);

    // Dynamic state check: Was checkout successful?
    final isSuccess = checkoutState is CheckoutDone && checkoutState.result is CheckoutSuccess;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC), //slate-50
      body: isSuccess
          ? _buildSuccessView(context, ref, checkoutState.result as CheckoutSuccess, theme)
          : Scaffold(
              backgroundColor: const Color(0xFFF8FAFC),
              appBar: AppBar(
                backgroundColor: Colors.white,
                title: const Text(
                  'Your Cart',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
              body: cart.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.shopping_cart_outlined,
                            size: 64,
                            color: Colors.grey.shade400,
                          ),
                          const SizedBox(height: 14),
                          const Text(
                            'Your cart is empty',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Add scheduler slots from the availability portal.',
                            style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
                          ),
                        ],
                      ),
                    )
                  : Column(
                      children: [
                        Expanded(
                          child: ListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            itemCount: cart.length,
                            itemBuilder: (_, i) => _CartItemCard(
                              item: cart[i],
                              index: i,
                            ),
                          ),
                        ),
                        _buildSummary(context, ref, cart, checkoutState, theme),
                      ],
                    ),
            ),
    );
  }

  /// 🌟 Renders a premium, centralized success receipt with one-click return to home
  Widget _buildSuccessView(
    BuildContext context,
    WidgetRef ref,
    CheckoutSuccess result,
    ThemeData theme,
  ) {
    final timeFormat = DateFormat('hh:mm a');

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC), // slate-50
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: const Text(
          'Booking Confirmed',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        automaticallyImplyLeading: false, // Prevents manual pop breaking the reset state
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24.0),
          physics: const BouncingScrollPhysics(),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              // Animated emerald success check circle
              Container(
                padding: const EdgeInsets.all(18),
                decoration: const BoxDecoration(
                  color: Color(0xFFD1FAE5), // emerald-100
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  color: Color(0xFF059669), // emerald-600
                  size: 64,
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                'Appointments Secured!',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'All selected caregiver timeslots have been atomically reserved in database.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: Colors.blueGrey.shade500,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: 24),

              // Detailed clinic receipt
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.01),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'BOOKING STATEMENT',
                      style: TextStyle(
                        fontSize: 11,
                        letterSpacing: 1.0,
                        fontWeight: FontWeight.w900,
                        color: Colors.blueGrey.shade400,
                      ),
                    ),
                    const SizedBox(height: 14),
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: result.bookings.length,
                      separatorBuilder: (context, index) => const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Divider(color: Color(0xFFF1F5F9), thickness: 1.2),
                      ),
                      itemBuilder: (context, i) {
                        final booking = result.bookings[i];
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(6),
                              decoration: BoxDecoration(
                                color: theme.colorScheme.primary.withValues(alpha: 0.08),
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.calendar_today_rounded,
                                color: theme.colorScheme.primary,
                                size: 14,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    booking.serviceName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14.5,
                                      color: Color(0xFF0F172A),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    'Physician: ${booking.caregiverName}',
                                    style: TextStyle(fontSize: 12, color: Colors.blueGrey.shade500, fontWeight: FontWeight.w500),
                                  ),
                                  const SizedBox(height: 1),
                                  Text(
                                    'Scheduled: ${DateFormat('EEEE, MMM d').format(booking.startTime)} · ${timeFormat.format(booking.startTime)}',
                                    style: TextStyle(fontSize: 12, color: Colors.blueGrey.shade500, fontWeight: FontWeight.w500),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '₹${booking.price.toStringAsFixed(0)}',
                              style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: theme.colorScheme.primary,
                                  fontSize: 14),
                            ),
                          ],
                        );
                      },
                    ),
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: Divider(color: Color(0xFFE2E8F0), thickness: 1.5),
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Total Price Charged',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF0F172A),
                            fontSize: 14.5,
                          ),
                        ),
                        Text(
                          '₹${result.totalPrice.toStringAsFixed(2)}',
                          style: TextStyle(
                            fontWeight: FontWeight.w900,
                            color: theme.colorScheme.primary,
                            fontSize: 17,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              // ⚡ Single Return Button — resets and pops directly back to slots home screen in 1 click!
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: () {
                    // Reset checkout provider to idle state
                    ref.read(checkoutProvider.notifier).reset();
                    // Navigate back cleanly in one single tap!
                    Navigator.pop(context);
                  },
                  style: FilledButton.styleFrom(
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Return to Home',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummary(
    BuildContext context,
    WidgetRef ref,
    List<CartItem> cart,
    CheckoutState checkoutState,
    ThemeData theme,
  ) {
    final total = cart.fold(0.0, (s, i) => s + i.price);

    // Scan for any client-side conflicts in the current cart items
    bool hasConflicts = false;
    for (final item in cart) {
      if (getCartConflictReason(item, cart) != null) {
        hasConflicts = true;
        break;
      }
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Total Summary (${cart.length} services)',
                  style: TextStyle(color: Colors.grey.shade600, fontWeight: FontWeight.w600),
                ),
                Text(
                  '₹${total.toStringAsFixed(2)}',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                    color: theme.colorScheme.primary,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // ⚠️ Cart Conflict Banner
            if (hasConflicts) ...[
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: Colors.orange.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.orange.shade200),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 24),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Scheduling conflicts detected in cart. Please remove overlapping slot reservations to proceed.',
                        style: TextStyle(
                          color: Colors.orange.shade900,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // 🚀 Server response banners (For failure states)
            if (checkoutState is CheckoutDone && checkoutState.result is CheckoutFailure) ...[
              _buildResultBanner(context, ref, checkoutState.result),
              const SizedBox(height: 16),
            ],

            // ⚡ Atomic Checkout Submit Button
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                onPressed: (checkoutState is CheckoutLoading || hasConflicts)
                    ? null
                    : () => ref.read(checkoutProvider.notifier).checkout(),
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  backgroundColor: hasConflicts ? Colors.grey.shade400 : null,
                ),
                child: checkoutState is CheckoutLoading
                    ? const SizedBox(
                        height: 24,
                        width: 24,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Confirm All Bookings (Atomic)',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResultBanner(
    BuildContext context,
    WidgetRef ref,
    CheckoutResult result,
  ) {
    final failure = result as CheckoutFailure;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.red.shade50,
        border: Border.all(color: Colors.red.shade300),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.cancel_rounded, color: Colors.red, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Server Atomic Rollback Triggered',
                  style: TextStyle(
                    color: Colors.red.shade900,
                    fontWeight: FontWeight.bold,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            failure.reason,
            style: TextStyle(color: Colors.red.shade800, fontSize: 13),
          ),
          const SizedBox(height: 4),
          Text(
            'Transaction aborted: 0 bookings saved to DB.',
            style: TextStyle(color: Colors.red.shade600, fontSize: 11.5, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// Renders a selected cart item card with live type-safety conflict feedback
class _CartItemCard extends ConsumerWidget {
  final CartItem item;
  final int index;

  const _CartItemCard({required this.item, required this.index});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    final conflictReason = getCartConflictReason(item, cart);
    final hasConflict = conflictReason != null;

    final timeFormat = DateFormat('hh:mm a');
    final endTime = item.startTime.add(Duration(minutes: item.durationMinutes));

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasConflict ? Colors.red.shade300 : Colors.grey.shade100,
          width: hasConflict ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: hasConflict 
                ? Colors.red.withValues(alpha: 0.04) 
                : Colors.black.withValues(alpha: 0.01),
            blurRadius: 8,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            leading: CircleAvatar(
              radius: 20,
              backgroundColor: hasConflict ? Colors.red.shade50 : Colors.blue.shade50,
              child: Icon(
                Icons.medical_services_outlined,
                color: hasConflict ? Colors.red : Colors.blue,
              ),
            ),
            title: Text(
              item.serviceName,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 4.0),
              child: Text(
                'Caregiver: ${item.caregiverName}\n'
                'Date: ${DateFormat('EEEE, MMM d').format(item.startTime)}\n'
                'Time: ${timeFormat.format(item.startTime)} — ${timeFormat.format(endTime)} (${item.durationMinutes} mins)\n'
                'Fee: ₹${item.price.toStringAsFixed(0)}',
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.4,
                  color: Colors.grey.shade700,
                ),
              ),
            ),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline_rounded, color: Colors.red),
              onPressed: () {
                ref.read(cartProvider.notifier).removeItem(index);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Removed service from cart'),
                    behavior: SnackBarBehavior.floating,
                    duration: Duration(seconds: 1),
                  ),
                );
              },
            ),
          ),
          
          // Live Warning Message Overlay
          if (hasConflict)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: const BorderRadius.only(
                  bottomLeft: Radius.circular(16),
                  bottomRight: Radius.circular(16),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline_rounded, color: Colors.red, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      conflictReason,
                      style: TextStyle(
                        color: Colors.red.shade900,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
