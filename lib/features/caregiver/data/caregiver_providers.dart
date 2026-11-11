import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'caregiver_api.dart';

/// The caregiver-bound token-refreshing Dio (overridden in `main`).
final caregiverDioProvider = Provider<Dio>(
  (ref) => throw UnimplementedError('override caregiverDioProvider'),
);

final caregiverApiProvider =
    Provider<CaregiverApi>((ref) => CaregiverApi(ref.read(caregiverDioProvider)));
