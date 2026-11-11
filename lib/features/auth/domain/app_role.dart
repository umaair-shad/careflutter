/// Which app a signed-in user belongs to.
enum AppRole {
  customer,
  caregiver;

  /// Backend role token (`CUSTOMER` / `CAREGIVER`).
  String get apiValue => this == AppRole.customer ? 'CUSTOMER' : 'CAREGIVER';

  /// Path prefix for role-scoped endpoints (`/customer` / `/caregiver`).
  String get pathPrefix => this == AppRole.customer ? 'customer' : 'caregiver';
}
