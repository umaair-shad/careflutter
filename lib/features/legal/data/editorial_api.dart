import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/env.dart';

class EditorialPageData {
  const EditorialPageData({
    required this.slug,
    required this.title,
    required this.content,
    this.updatedAt,
  });

  final String slug;
  final String title;
  final String content;
  final DateTime? updatedAt;

  factory EditorialPageData.fromJson(Map<String, dynamic> json) {
    final rawDate = json['updatedAt'];
    return EditorialPageData(
      slug: (json['slug'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      content: (json['content'] ?? '').toString(),
      updatedAt: rawDate is String ? DateTime.tryParse(rawDate) : null,
    );
  }
}

class EditorialContactInfo {
  const EditorialContactInfo({
    required this.email,
    required this.caregiverEmail,
    required this.pressEmail,
    required this.phone,
    required this.whatsapp,
    required this.address,
    required this.hours,
  });

  final String email;
  final String caregiverEmail;
  final String pressEmail;
  final String phone;
  final String whatsapp;
  final String address;
  final String hours;

  static const defaults = EditorialContactInfo(
    email: 'info@caresaath.com',
    caregiverEmail: 'caregivers@caresaath.pk',
    pressEmail: 'hello@caresaath.pk',
    phone: '+92 42 111 227 372',
    whatsapp: '+92 300 2273728',
    address: 'Main Gulberg III, Lahore, Pakistan',
    hours: 'Mon – Sat: 9:00 AM – 9:00 PM PKT',
  );

  String get phoneDial => phone.replaceAll(RegExp(r'[^0-9+]'), '');
  String get whatsappDigits => whatsapp.replaceAll(RegExp(r'[^0-9]'), '');

  factory EditorialContactInfo.fromJson(Map<String, dynamic> json) {
    String pick(String key, String fallback) {
      final v = (json[key] ?? '').toString().trim();
      return v.isNotEmpty ? v : fallback;
    }

    return EditorialContactInfo(
      email: pick('email', defaults.email),
      caregiverEmail: pick('caregiverEmail', defaults.caregiverEmail),
      pressEmail: pick('pressEmail', defaults.pressEmail),
      phone: pick('phone', defaults.phone),
      whatsapp: pick('whatsapp', defaults.whatsapp),
      address: pick('address', defaults.address),
      hours: pick('hours', defaults.hours),
    );
  }
}

Dio _createPublicDio() {
  return Dio(
    BaseOptions(
      baseUrl: Env.apiBaseUrl,
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 15),
      headers: {
        'Accept': 'application/json',
        if (Env.apiAccessKey.isNotEmpty) 'x-api-key': Env.apiAccessKey,
      },
    ),
  );
}

final editorialPageProvider =
    FutureProvider.autoDispose.family<EditorialPageData?, String>((ref, slug) async {
  try {
    final dio = _createPublicDio();
    final res = await dio.get<Map<String, dynamic>>('/editorial/pages/$slug');
    final data = res.data;
    if (data == null || (data['content']?.toString().trim().isEmpty ?? true)) {
      return null;
    }
    return EditorialPageData.fromJson(data);
  } catch (_) {
    return null;
  }
});

final editorialContactInfoProvider =
    FutureProvider.autoDispose<EditorialContactInfo>((ref) async {
  try {
    final dio = _createPublicDio();
    final res = await dio.get<Map<String, dynamic>>('/editorial/contact-info');
    final data = res.data;
    if (data == null) return EditorialContactInfo.defaults;
    return EditorialContactInfo.fromJson(data);
  } catch (_) {
    return EditorialContactInfo.defaults;
  }
});
