import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'caregiver_api.dart';

/// Selected bottom-nav tab in the caregiver shell (0=Today…4=More).
class CaregiverTab extends Notifier<int> {
  @override
  int build() => 0;
  void select(int index) => state = index;
}

final caregiverTabProvider =
    NotifierProvider<CaregiverTab, int>(CaregiverTab.new);

/// The caregiver-bound token-refreshing Dio (overridden in `main`).
final caregiverDioProvider = Provider<Dio>(
  (ref) => throw UnimplementedError('override caregiverDioProvider'),
);

final caregiverApiProvider =
    Provider<CaregiverApi>((ref) => CaregiverApi(ref.read(caregiverDioProvider)));
