import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/messages_provider.dart';
import '../../../core/theme/spacing.dart';
import '../../../shared/widgets/app_screen.dart';
import '../domain/caregiver_directory.dart';
import '../domain/customer_enums.dart';
import 'customer_live_radar.dart';

/// Optional pre-selected values passed from Customer Home's quick-care card.
class EmergencyRouteArgs {
  const EmergencyRouteArgs({
    this.specialty,
    this.addressId,
    this.useGps = false,
  });

  final Specialty? specialty;
  final String? addressId;
  final bool useGps;
}

/// "Need care now" — unified Live Care Broadcast Radar screen. Replaces the
/// legacy caregiver-picker emergency screen so families broadcast to nearby
/// verified professionals, watch the expanding radar, and accept live offers.
class EmergencyScreen extends ConsumerWidget {
  const EmergencyScreen({
    super.key,
    this.initialSpecialty,
    this.initialAddressId,
    this.initialUseGps = false,
    this.onBook,
    this.onAddAddress,
    this.onAddPatient,
  });

  final Specialty? initialSpecialty;
  final String? initialAddressId;
  final bool initialUseGps;
  final void Function(NearbyCaregiver caregiver, String? addressId)? onBook;
  final VoidCallback? onAddAddress;
  final VoidCallback? onAddPatient;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translateProvider);
    return AppScreen(
      title: t('p4Customer.emergency.title'),
      showBack: true,
      child: Padding(
        padding: const EdgeInsets.only(bottom: Space.xxl),
        child: CustomerLiveRadarSection(
          initialSpecialty: initialSpecialty,
          initialAddressId: initialAddressId,
          initialUrgent: false,
        ),
      ),
    );
  }
}
