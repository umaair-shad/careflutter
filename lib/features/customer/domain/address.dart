/// Customer address (`Address` in caregiver.ts) and its create/update DTO.
/// Latitude/longitude are Decimal strings (up to 8 dp).
class Address {
  const Address({
    required this.id,
    required this.userId,
    this.label,
    required this.addressLine,
    required this.city,
    required this.latitude,
    required this.longitude,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String userId;
  final String? label;
  final String addressLine;
  final String city;
  final String latitude;
  final String longitude;
  final String createdAt;
  final String updatedAt;

  factory Address.fromJson(Map<String, dynamic> j) => Address(
        id: j['id'] as String,
        userId: j['userId'] as String? ?? '',
        label: j['label'] as String?,
        addressLine: j['addressLine'] as String? ?? '',
        city: j['city'] as String? ?? '',
        latitude: j['latitude'] as String? ?? '',
        longitude: j['longitude'] as String? ?? '',
        createdAt: j['createdAt'] as String? ?? '',
        updatedAt: j['updatedAt'] as String? ?? '',
      );
}

/// POST/PATCH `/customer/addresses` body (`AddressInput`).
class AddressInput {
  const AddressInput({
    this.label,
    required this.addressLine,
    required this.city,
    required this.latitude,
    required this.longitude,
  });

  final String? label;
  final String addressLine;
  final String city;

  /// Decimal strings, up to 8 decimal places.
  final String latitude;
  final String longitude;

  Map<String, dynamic> toJson() => {
        if (label != null) 'label': label,
        'addressLine': addressLine,
        'city': city,
        'latitude': latitude,
        'longitude': longitude,
      };
}
