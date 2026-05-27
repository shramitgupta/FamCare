import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import '../providers/providers.dart';
import '../models/models.dart';
import 'cart_screen.dart';

const _demoPatientId = 'a1000000-0000-0000-0000-000000000001';

IconData getServiceIcon(String name) {
  final lowercaseName = name.toLowerCase();
  if (lowercaseName.contains('checkup')) return Icons.local_hospital_outlined;
  if (lowercaseName.contains('physio')) return Icons.accessibility_new_outlined;
  if (lowercaseName.contains('blood') || lowercaseName.contains('test')) return Icons.bloodtype_outlined;
  if (lowercaseName.contains('mental') || lowercaseName.contains('consult')) return Icons.psychology_outlined;
  return Icons.healing_outlined;
}

Color getServiceColor(String name) {
  final lowercaseName = name.toLowerCase();
  if (lowercaseName.contains('checkup')) return const Color(0xFF4F46E5); // Indigo
  if (lowercaseName.contains('physio')) return const Color(0xFF0D9488); // Teal
  if (lowercaseName.contains('blood') || lowercaseName.contains('test')) return const Color(0xFFE11D48); // Rose
  if (lowercaseName.contains('mental') || lowercaseName.contains('consult')) return const Color(0xFF7C3AED); // Purple
  return const Color(0xFF4F46E5);
}

String getServiceTagline(String name) {
  final lowercaseName = name.toLowerCase();
  if (lowercaseName.contains('checkup')) return 'Routine wellness check';
  if (lowercaseName.contains('physio')) return 'Physical rehabilitation';
  if (lowercaseName.contains('blood') || lowercaseName.contains('test')) return 'Lab panel screening';
  if (lowercaseName.contains('mental') || lowercaseName.contains('consult')) return 'Consultation & guidance';
  return 'Care specialty consult';
}

class CaregiverGroup {
  final String caregiverId;
  final String caregiverName;
  final List<SlotModel> slots;

  CaregiverGroup({
    required this.caregiverId,
    required this.caregiverName,
    required this.slots,
  });
}

/// Dynamic horizontal Date Selection Card
class DateCardItem {
  final DateTime date;
  final String weekday;
  final String dayNumber;

  DateCardItem({
    required this.date,
    required this.weekday,
    required this.dayNumber,
  });
}

class SlotSelectionScreen extends ConsumerStatefulWidget {
  const SlotSelectionScreen({super.key});

  @override
  ConsumerState<SlotSelectionScreen> createState() => _SlotSelectionScreenState();
}

class _SlotSelectionScreenState extends ConsumerState<SlotSelectionScreen> {
  String? _selectedServiceId;
  DateTime _selectedDate = DateTime.now().add(const Duration(days: 1));

  // Generates next 7 days for the fast-access date strip
  List<DateCardItem> _generateDateStrip() {
    final today = DateTime.now();
    return List.generate(7, (i) {
      final date = today.add(Duration(days: i + 1));
      return DateCardItem(
        date: date,
        weekday: DateFormat('EEE').format(date).toUpperCase(),
        dayNumber: DateFormat('d').format(date),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final cart = ref.watch(cartProvider);
    final theme = Theme.of(context);
    final dateStrip = _generateDateStrip();
    final servicesAsync = ref.watch(servicesProvider);

    // Auto-select the first service once services are dynamically loaded from DB
    ref.listen<AsyncValue<List<ServiceModel>>>(servicesProvider, (previous, next) {
      if (_selectedServiceId == null && next is AsyncData<List<ServiceModel>> && next.value.isNotEmpty) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) {
            setState(() {
              _selectedServiceId = next.value.first.id;
            });
          }
        });
      }
    });

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC), // Tailored slate-50 background
      appBar: AppBar(
        backgroundColor: Colors.white,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.spa_rounded,
                color: theme.colorScheme.primary,
                size: 24,
              ),
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'FamCARE',
                  style: TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 18,
                    letterSpacing: 0.2,
                  ),
                ),
                Text(
                  'Medical Scheduling Engine',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey.shade500,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.05),
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    icon: Icon(
                      Icons.shopping_bag_outlined,
                      color: theme.colorScheme.primary,
                      size: 22,
                    ),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const CartScreen()),
                    ),
                  ),
                ),
                if (cart.isNotEmpty)
                  Positioned(
                    right: 0,
                    top: 2,
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.error,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 2),
                      ),
                      constraints: const BoxConstraints(
                        minWidth: 18,
                        minHeight: 18,
                      ),
                      child: Text(
                        '${cart.length}',
                        style: const TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
      body: CustomScrollView(
        physics: const BouncingScrollPhysics(),
        slivers: [
          // 📊 Luxury Portal Hero Header
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(left: 18, right: 18, top: 16, bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Choose Service Type',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: Colors.blueGrey.shade800,
                    ),
                  ),
                  Text(
                    'Tap a medical specialty below to browse available slots',
                    style: TextStyle(fontSize: 13, color: Colors.blueGrey.shade500),
                  ),
                ],
              ),
            ),
          ),

          // 💼 Horizontal Visual Specialty Cards
          SliverToBoxAdapter(
            child: SizedBox(
              height: 120,
              child: servicesAsync.when(
                loading: () => const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: CircularProgressIndicator(),
                  ),
                ),
                error: (error, stack) => Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.error_outline, color: Colors.red),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Error loading services: $error',
                            style: const TextStyle(color: Colors.red, fontSize: 13),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.refresh, size: 20),
                          onPressed: () => ref.invalidate(servicesProvider),
                        ),
                      ],
                    ),
                  ),
                ),
                data: (services) {
                  if (services.isEmpty) {
                    return Center(
                      child: Text(
                        'No medical services available',
                        style: TextStyle(color: Colors.blueGrey.shade600, fontSize: 13),
                      ),
                    );
                  }

                  return ListView.builder(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    physics: const BouncingScrollPhysics(),
                    itemCount: services.length,
                    itemBuilder: (context, index) {
                      final service = services[index];
                      final isSelected = _selectedServiceId == service.id;
                      final themeColor = getServiceColor(service.name);
                      final icon = getServiceIcon(service.name);
                      final tagline = getServiceTagline(service.name);

                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            _selectedServiceId = service.id;
                          });
                        },
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 250),
                          width: 140,
                          margin: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isSelected ? themeColor : Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isSelected ? themeColor : const Color(0xFFE2E8F0),
                            ),
                            boxShadow: [
                              if (isSelected)
                                BoxShadow(
                                  color: themeColor.withValues(alpha: 0.35),
                                  blurRadius: 12,
                                  offset: const Offset(0, 4),
                                )
                              else
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.02),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Icon(
                                icon,
                                color: isSelected ? Colors.white : themeColor,
                                size: 26,
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    service.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13.5,
                                      color: isSelected ? Colors.white : Colors.blueGrey.shade800,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    tagline,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10,
                                      color: isSelected ? Colors.white.withValues(alpha: 0.8) : Colors.blueGrey.shade400,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ),

          // 📅 Interactive Calendar Header
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(left: 18, right: 18, top: 16, bottom: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Select Date',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Colors.blueGrey.shade800,
                        ),
                      ),
                      Text(
                        'Fast-access calendar or custom date selector',
                        style: TextStyle(fontSize: 13, color: Colors.blueGrey.shade500),
                      ),
                    ],
                  ),
                  IconButton(
                    onPressed: _pickDate,
                    icon: Icon(
                      Icons.calendar_month_outlined,
                      color: theme.colorScheme.primary,
                      size: 24,
                    ),
                    style: IconButton.styleFrom(
                      backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.06),
                      padding: const EdgeInsets.all(10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 🗓️ Horizontal Calendar Strip
          SliverToBoxAdapter(
            child: SizedBox(
              height: 84,
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                physics: const BouncingScrollPhysics(),
                itemCount: dateStrip.length,
                itemBuilder: (context, index) {
                  final dayItem = dateStrip[index];
                  final isSelected = _selectedDate.year == dayItem.date.year &&
                      _selectedDate.month == dayItem.date.month &&
                      _selectedDate.day == dayItem.date.day;

                  return GestureDetector(
                    onTap: () {
                      setState(() {
                        _selectedDate = dayItem.date;
                      });
                    },
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      width: 58,
                      margin: const EdgeInsets.symmetric(horizontal: 5, vertical: 4),
                      decoration: BoxDecoration(
                        color: isSelected ? theme.colorScheme.primary : Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected ? theme.colorScheme.primary : const Color(0xFFE2E8F0),
                        ),
                        boxShadow: [
                          if (isSelected)
                            BoxShadow(
                              color: theme.colorScheme.primary.withValues(alpha: 0.3),
                              blurRadius: 8,
                              offset: const Offset(0, 3),
                            ),
                        ],
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            dayItem.weekday,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: isSelected ? Colors.white.withValues(alpha: 0.8) : Colors.blueGrey.shade400,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            dayItem.dayNumber,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: isSelected ? Colors.white : Colors.blueGrey.shade800,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ),

          // Divider decoration
          const SliverToBoxAdapter(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              child: Divider(color: Color(0xFFF1F5F9), thickness: 1.5),
            ),
          ),

          // 🧑‍⚕️ Grid/List of Available Caregivers & Choice Chips
          _buildSliverSlotList(theme),
        ],
      ),
    );
  }

  Widget _buildSliverSlotList(ThemeData theme) {
    if (_selectedServiceId == null) {
      return SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.medical_services_rounded,
                size: 72,
                color: theme.colorScheme.primary.withValues(alpha: 0.15),
              ),
              const SizedBox(height: 14),
              const Text(
                'Ready to Schedule',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
              ),
              const SizedBox(height: 4),
              Text(
                'Please select a medical service category\nabove to list all active caregivers.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade600, fontSize: 13, height: 1.4),
              ),
            ],
          ),
        ),
      );
    }

    final query = SlotQuery(
      serviceId: _selectedServiceId!,
      date: _selectedDate,
    );
    final slotsAsync = ref.watch(availableSlotsProvider(query));

    return slotsAsync.when(
      loading: () => const SliverFillRemaining(
        hasScrollBody: false,
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (err, _) => SliverFillRemaining(
        hasScrollBody: false,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline_rounded, size: 54, color: Colors.red),
                const SizedBox(height: 12),
                Text(
                  'Could not query scheduling slots.\n$err',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w500, color: Color(0xFF0F172A)),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: () => ref.invalidate(availableSlotsProvider(query)),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh Slot Matrix'),
                ),
              ],
            ),
          ),
        ),
      ),
      data: (slots) {
        if (slots.isEmpty) {
          return SliverFillRemaining(
            hasScrollBody: false,
            child: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.event_busy_outlined,
                    size: 64,
                    color: Colors.grey.shade300,
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'No Slots Available Today',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Try another calendar date or select another specialty.',
                    style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
                  ),
                ],
              ),
            ),
          );
        }

        // Group slots by Caregiver dynamically for a premium grid layout
        final Map<String, CaregiverGroup> grouped = {};
        for (final slot in slots) {
          grouped.putIfAbsent(
            slot.caregiverId,
            () => CaregiverGroup(
              caregiverId: slot.caregiverId,
              caregiverName: slot.caregiverName,
              slots: [],
            ),
          ).slots.add(slot);
        }
        final caregiverGroups = grouped.values.toList();

        return SliverPadding(
          padding: const EdgeInsets.only(left: 14, right: 14, bottom: 30),
          sliver: SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) => _CaregiverSlotCard(
                group: caregiverGroups[index],
                patientId: _demoPatientId,
                theme: theme,
              ),
              childCount: caregiverGroups.length,
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 90)),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: Theme.of(context).colorScheme.copyWith(
                  primary: Theme.of(context).colorScheme.primary,
                ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      setState(() {
        _selectedDate = picked;
      });
    }
  }
}

class _CaregiverSlotCard extends ConsumerWidget {
  final CaregiverGroup group;
  final String patientId;
  final ThemeData theme;

  const _CaregiverSlotCard({
    required this.group,
    required this.patientId,
    required this.theme,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    final timeFormat = DateFormat('hh:mm a');

    // Bio descriptors matching actual caregiver seed roles dynamically
    String getCaregiverRole() {
      if (group.caregiverName.contains('Dr.')) return 'Primary Care Physician';
      if (group.caregiverName.contains('Nurse')) return 'Therapeutic Practitioner';
      return 'Licensed Clinical Specialist';
    }

    // Average ratings simulation for a stunning, trustworthy clinical feel
    String getCaregiverRating() {
      if (group.caregiverName.contains('Dr.')) return '4.9 (124 reviews)';
      if (group.caregiverName.contains('Nurse')) return '4.8 (98 reviews)';
      return '4.9 (76 reviews)';
    }

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFF1F5F9)), // slate-100
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.015),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 🧑‍⚕️ Premium Caregiver Profile Header
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: theme.colorScheme.primary.withValues(alpha: 0.08),
                  child: Text(
                    group.caregiverName.replaceAll('Dr. ', '').replaceAll('Nurse ', '').replaceAll('Therapist ', '')[0],
                    style: TextStyle(
                      color: theme.colorScheme.primary,
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            group.caregiverName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 15.5,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.verified_user_rounded,
                            color: Color(0xFF0D9488), // Teal Verified
                            size: 16,
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        getCaregiverRole(),
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.blueGrey.shade500,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          const Icon(
                            Icons.star_rounded,
                            color: Colors.amber,
                            size: 14,
                          ),
                          const SizedBox(width: 3),
                          Text(
                            getCaregiverRating(),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: Colors.blueGrey.shade600,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            height: 10,
                            width: 1.5,
                            color: Colors.grey.shade300,
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            Icons.payments_outlined,
                            color: theme.colorScheme.primary,
                            size: 13,
                          ),
                          const SizedBox(width: 3.5),
                          Text(
                            '₹${group.slots.first.price.toStringAsFixed(0)}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: theme.colorScheme.primary,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16),
            child: Divider(color: Color(0xFFF1F5F9), height: 1, thickness: 1.2),
          ),

          // 🕒 Availability Chips Area
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'BOOKING TIMINGS',
                      style: TextStyle(
                        fontSize: 10.5,
                        letterSpacing: 0.8,
                        fontWeight: FontWeight.w800,
                        color: Colors.blueGrey.shade500,
                      ),
                    ),
                    Text(
                      '${group.slots.length} available slots',
                      style: TextStyle(fontSize: 11, color: Colors.blueGrey.shade400, fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // Choice Chips List
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: group.slots.map((slot) {
                    final isInCart = cart.any(
                      (c) =>
                          c.caregiverId == slot.caregiverId &&
                          c.startTime == slot.startTime,
                    );

                    final displayStr = timeFormat.format(slot.startTime);

                    return ChoiceChip(
                      label: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isInCart) ...[
                            const Icon(
                              Icons.check_circle_rounded,
                              size: 14,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            displayStr,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: isInCart ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                        ],
                      ),
                      selected: isInCart,
                      selectedColor: const Color(0xFF10B981), // Vibrant Success Green
                      backgroundColor: const Color(0xFFF1F5F9), // slate-100 background
                      disabledColor: Colors.grey.shade200,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                        side: BorderSide(
                          color: isInCart ? const Color(0xFF10B981) : Colors.transparent,
                        ),
                      ),
                      onSelected: (selected) {
                        if (isInCart) {
                          final cartIndex = cart.indexWhere(
                            (c) =>
                                c.caregiverId == slot.caregiverId &&
                                c.startTime == slot.startTime,
                          );
                          if (cartIndex != -1) {
                            ref.read(cartProvider.notifier).removeItem(cartIndex);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Removed slot from cart'),
                                behavior: SnackBarBehavior.floating,
                                duration: Duration(seconds: 1),
                              ),
                            );
                          }
                        } else {
                          ref.read(cartProvider.notifier).addItem(
                                CartItem(
                                  serviceId: slot.serviceId,
                                  serviceName: slot.serviceName,
                                  caregiverId: slot.caregiverId,
                                  caregiverName: slot.caregiverName,
                                  patientId: patientId,
                                  startTime: slot.startTime,
                                  durationMinutes: slot.durationMinutes,
                                  price: slot.price,
                                ),
                              );
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Added $displayStr (${slot.serviceName} - ₹${slot.price.toStringAsFixed(0)}) to cart'),
                              behavior: SnackBarBehavior.floating,
                              duration: const Duration(seconds: 1),
                              action: SnackBarAction(
                                label: 'VIEW CART',
                                textColor: Colors.yellow,
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(builder: (_) => const CartScreen()),
                                  );
                                },
                              ),
                            ),
                          );
                        }
                      },
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
