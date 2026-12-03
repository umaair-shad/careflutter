import 'package:flutter_test/flutter_test.dart';
import 'package:caresaath/features/caregiver/domain/booking.dart';
import 'package:caresaath/features/caregiver/domain/care_request.dart';
import 'package:caresaath/features/caregiver/domain/caregiver_profile.dart';
import 'package:caresaath/features/caregiver/domain/earnings.dart';
import 'package:caresaath/features/caregiver/domain/enums.dart';
import 'package:caresaath/features/caregiver/domain/medical_order.dart';
import 'package:caresaath/features/caregiver/domain/notification.dart';
import 'package:caresaath/features/caregiver/domain/paginated.dart';
import 'package:caresaath/features/caregiver/domain/safety.dart';
import 'package:caresaath/features/caregiver/domain/visit.dart';

void main() {
  group('enums', () {
    test('fromWire maps backend strings', () {
      expect(Specialty.fromWire('POST_SURGERY_CARE'), Specialty.postSurgeryCare);
      expect(VisitStatus.fromWire('CHECKED_IN'), VisitStatus.checkedIn);
      expect(PayoutStatus.fromWire('TRANSFERRED'), PayoutStatus.transferred);
      expect(LicenseBody.fromWire('PMDC'), LicenseBody.pmdc);
      expect(VerificationStatus.fromWire('APPROVED'),
          VerificationStatus.approved);
    });

    test('wire round-trips', () {
      expect(Specialty.doctor.wire, 'DOCTOR');
      expect(VisitStatus.inProgress.wire, 'IN_PROGRESS');
    });

    test('unknown value throws', () {
      expect(() => VisitStatus.fromWire('NOPE'), throwsArgumentError);
    });
  });

  test('CaregiverProfileRow parses nested serviceArea and nullables', () {
    final p = CaregiverProfileRow.fromJson({
      'id': 'cg1',
      'userId': 'u1',
      'cnic': '***********11-1',
      'licenseNumber': 'PMDC-123',
      'licenseBody': 'PMDC',
      'pmdcExpiryDate': '2027-01-01T00:00:00.000Z',
      'pncExpiryDate': null,
      'specialty': 'DOCTOR',
      'experienceYears': 8,
      'bio': 'Experienced',
      'photoKey': null,
      'serviceArea': {
        'cities': ['Lahore', 'Karachi']
      },
      'ratePerVisit': 250000,
      'minRatePerVisit': 150000,
      'maxRatePerVisit': 400000,
      'commissionRateId': 'cr1',
      'verificationStatus': 'APPROVED',
      'approvedAt': '2026-01-01T00:00:00.000Z',
      'reverifyDueAt': null,
      'ratingAverage': '4.80',
      'ratingCount': 12,
      'badge': 'GOLD',
      'createdAt': '2025-12-01T00:00:00.000Z',
      'updatedAt': '2026-01-01T00:00:00.000Z',
    });

    expect(p.id, 'cg1');
    expect(p.licenseBody, LicenseBody.pmdc);
    expect(p.specialty, Specialty.doctor);
    expect(p.serviceAreaCities, ['Lahore', 'Karachi']);
    expect(p.ratePerVisit, 250000);
    expect(p.verificationStatus, VerificationStatus.approved);
    expect(p.badge, CaregiverBadge.gold);
    expect(p.ratingAverage, '4.80');
    expect(p.pncExpiryDate, isNull);
    expect(p.photoKey, isNull);
  });

  test('MyCaregiverProfile parses profile + documents + flags', () {
    final mp = MyCaregiverProfile.fromJson({
      'id': 'cg1',
      'userId': 'u1',
      'cnic': null,
      'licenseNumber': 'PNC-9',
      'licenseBody': 'PNC',
      'specialty': 'NURSING',
      'experienceYears': null,
      'bio': null,
      'photoKey': null,
      'serviceArea': {'cities': <String>[]},
      'ratePerVisit': 100000,
      'commissionRateId': 'cr1',
      'verificationStatus': 'PENDING',
      'approvedAt': null,
      'reverifyDueAt': null,
      'ratingAverage': '0',
      'ratingCount': 0,
      'createdAt': '2026-01-01T00:00:00.000Z',
      'updatedAt': '2026-01-01T00:00:00.000Z',
      'documents': [
        {
          'id': 'd1',
          'caregiverId': 'cg1',
          'type': 'LICENSE',
          'fileKey': 'k',
          'mimeType': 'application/pdf',
          'sizeBytes': 2048,
          'createdAt': '2026-01-01T00:00:00.000Z',
        }
      ],
      'credentialReviews': [],
      'commissionRate': {
        'id': 'cr1',
        'category': 'NURSING',
        'percentage': '15.00',
        'effectiveFrom': '2025-01-01T00:00:00.000Z',
        'createdAt': '2025-01-01T00:00:00.000Z',
        'updatedAt': '2025-01-01T00:00:00.000Z',
      },
      'acceptingImmediate': true,
      'availableNow': false,
    });

    expect(mp.profile.specialty, Specialty.nursing);
    expect(mp.documents.single.type, DocType.license);
    expect(mp.commissionRate.percentage, '15.00');
    expect(mp.acceptingImmediate, true);
    expect(mp.availableNow, false);
  });

  test('CaregiverRadarResponse parses live requests and counter-offer bounds', () {
    final r = CaregiverRadarResponse.fromJson({
      'online': true,
      'availableNow': true,
      'lat': 31.52,
      'lng': 74.35,
      'items': [
        {
          'id': 'req1',
          'specialty': 'NURSING',
          'bookingType': 'SINGLE',
          'isUrgent': true,
          'city': 'Lahore',
          'addressPreview': 'Lahore',
          'lat': 31.521,
          'lng': 74.358,
          'patientFirstName': 'Ali',
          'offeredRate': 150000,
          'minRatePerVisit': 120000,
          'maxRatePerVisit': 200000,
          'visitCount': 1,
          'scheduledDate': '2026-12-04',
          'timeWindowStart': '10:00',
          'timeWindowEnd': '11:00',
          'distanceMeters': 1200,
          'etaMinutes': 5,
          'currentRadiusMeters': 5000,
          'expiresAt': '2026-12-04T10:00:00.000Z',
        }
      ],
    });
    expect(r.online, true);
    expect(r.items.single.patientFirstName, 'Ali');
    expect(r.items.single.offeredRate, 150000);
  });

  test('CaregiverBookingListItem parses booking + patient + visits', () {
    final item = CaregiverBookingListItem.fromJson({
      'id': 'bk1',
      'customerId': 'cu1',
      'patientId': 'pt1',
      'caregiverId': 'cg1',
      'addressId': 'ad1',
      'type': 'SINGLE',
      'recurrenceRule': null,
      'startDate': '2026-02-01T00:00:00.000Z',
      'endDate': '2026-02-01T00:00:00.000Z',
      'timeWindowStart': '09:00',
      'timeWindowEnd': '11:00',
      'serviceType': 'NURSING',
      'rateSnapshot': 120000,
      'promoCodeId': null,
      'discountAmount': 0,
      'status': 'REQUESTED',
      'respondBy': '2026-01-31T00:00:00.000Z',
      'cancelledAt': null,
      'cancelledById': null,
      'cancelReason': null,
      'createdAt': '2026-01-30T00:00:00.000Z',
      'updatedAt': '2026-01-30T00:00:00.000Z',
      'patient': {'id': 'pt1', 'name': 'Dada', 'relationship': 'FAMILY_MEMBER'},
      'address': {
        'id': 'ad1',
        'userId': 'cu1',
        'label': 'Home',
        'addressLine': '1 St',
        'city': 'Lahore',
        'latitude': '31.5',
        'longitude': '74.3',
        'createdAt': '2026-01-01T00:00:00.000Z',
        'updatedAt': '2026-01-01T00:00:00.000Z',
      },
      'visits': [
        {
          'id': 'v1',
          'bookingId': 'bk1',
          'scheduledDate': '2026-02-01T00:00:00.000Z',
          'timeWindowStart': '09:00',
          'timeWindowEnd': '11:00',
          'status': 'REQUESTED',
          'enRouteAt': null,
          'checkInAt': null,
          'checkOutAt': null,
          'checkInMethod': null,
          'checkOutMethod': null,
          'checkInLat': null,
          'checkInLng': null,
          'checkOutLat': null,
          'checkOutLng': null,
          'rescheduledFromId': null,
          'createdAt': '2026-01-30T00:00:00.000Z',
          'updatedAt': '2026-01-30T00:00:00.000Z',
        }
      ],
    });

    expect(item.booking.type, BookingType.single);
    expect(item.booking.status, CaregiverBookingStatus.requested);
    expect(item.patient.relationship, PatientRelation.familyMember);
    expect(item.address.city, 'Lahore');
    expect(item.visits.single.status, VisitStatus.requested);
  });

  test('CaregiverVisitDetail parses nested booking/patient/history/payments',
      () {
    final d = CaregiverVisitDetail.fromJson({
      'id': 'v1',
      'bookingId': 'bk1',
      'scheduledDate': '2026-02-01T00:00:00.000Z',
      'timeWindowStart': '09:00',
      'timeWindowEnd': '11:00',
      'status': 'CHECKED_IN',
      'enRouteAt': '2026-02-01T08:30:00.000Z',
      'checkInAt': '2026-02-01T09:05:00.000Z',
      'checkOutAt': null,
      'checkInMethod': 'GPS',
      'checkOutMethod': null,
      'checkInLat': '31.52',
      'checkInLng': '74.35',
      'checkOutLat': null,
      'checkOutLng': null,
      'rescheduledFromId': null,
      'createdAt': '2026-01-30T00:00:00.000Z',
      'updatedAt': '2026-02-01T09:05:00.000Z',
      'booking': {
        'id': 'bk1',
        'customerId': 'cu1',
        'patientId': 'pt1',
        'caregiverId': 'cg1',
        'addressId': 'ad1',
        'type': 'SINGLE',
        'recurrenceRule': null,
        'startDate': '2026-02-01T00:00:00.000Z',
        'endDate': '2026-02-01T00:00:00.000Z',
        'timeWindowStart': '09:00',
        'timeWindowEnd': '11:00',
        'serviceType': 'NURSING',
        'rateSnapshot': 120000,
        'promoCodeId': null,
        'discountAmount': 0,
        'status': 'CONFIRMED',
        'respondBy': '2026-01-31T00:00:00.000Z',
        'cancelledAt': null,
        'cancelledById': null,
        'cancelReason': null,
        'createdAt': '2026-01-30T00:00:00.000Z',
        'updatedAt': '2026-01-30T00:00:00.000Z',
        'patient': {
          'id': 'pt1',
          'ownerUserId': 'cu1',
          'name': 'Dada',
          'relationship': 'FAMILY_MEMBER',
          'dateOfBirth': null,
          'gender': 'M',
          'medicalContext': 'Diabetic',
          'createdAt': '2026-01-01T00:00:00.000Z',
          'updatedAt': '2026-01-01T00:00:00.000Z',
        },
        'address': {
          'id': 'ad1',
          'userId': 'cu1',
          'label': 'Home',
          'addressLine': '1 St',
          'city': 'Lahore',
          'latitude': '31.5',
          'longitude': '74.3',
          'createdAt': '2026-01-01T00:00:00.000Z',
          'updatedAt': '2026-01-01T00:00:00.000Z',
        },
        'prescriptions': [],
        'customer': {'id': 'cu1', 'phone': '+92300', 'fullName': 'Sara'},
      },
      'statusHistory': [
        {
          'id': 'h1',
          'visitId': 'v1',
          'fromStatus': 'CONFIRMED',
          'toStatus': 'EN_ROUTE',
          'actorId': 'cg1',
          'at': '2026-02-01T08:30:00.000Z',
        }
      ],
      'note': null,
      'review': null,
      'payments': [
        {
          'id': 'pay1',
          'method': 'CASH',
          'status': 'PENDING',
          'amount': 120000,
          'caregiverAmount': 102000,
          'paidAt': null,
        }
      ],
    });

    expect(d.visit.status, VisitStatus.checkedIn);
    expect(d.visit.checkInMethod, CheckMethod.gps);
    expect(d.visit.checkInLat, '31.52');
    expect(d.patient.medicalContext, 'Diabetic');
    expect(d.customer.fullName, 'Sara');
    expect(d.statusHistory.single.toStatus, VisitStatus.enRoute);
    expect(d.payments.single.method, PaymentMethod.cash);
    expect(d.note, isNull);
  });

  test('MedicalOrder parses medicines and lab tests', () {
    final mo = MedicalOrder.fromJson({
      'id': 'mo1',
      'visitId': 'v1',
      'doctorId': 'cg1',
      'patientId': 'pt1',
      'diagnosis': 'Flu',
      'medicines': [
        {
          'name': 'Panadol',
          'dosage': '500mg',
          'frequency': 'TID',
          'duration': '5d',
        }
      ],
      'labTests': [
        {'name': 'CBC', 'instructions': 'Fasting'}
      ],
      'createdAt': '2026-02-01T10:00:00.000Z',
    });
    expect(mo.diagnosis, 'Flu');
    expect(mo.medicines.single.name, 'Panadol');
    expect(mo.medicines.single.frequency, 'TID');
    expect(mo.labTests.single.name, 'CBC');
  });

  test('Earnings parses money and recent payout requests', () {
    final e = Earnings.fromJson({
      'availableAmount': 500000,
      'availableCount': 4,
      'pendingAmount': 120000,
      'pendingCount': 1,
      'lifetimeEarnings': 2000000,
      'lifetimeCommission': 300000,
      'lifetimeVisits': 40,
      'recentPayoutRequests': [
        {
          'id': 'pr1',
          'caregiverId': 'cg1',
          'payoutAccountId': 'pa1',
          'amount': 300000,
          'status': 'TRANSFERRED',
          'requestedAt': '2026-01-20T00:00:00.000Z',
          'processedAt': '2026-01-21T00:00:00.000Z',
        }
      ],
    });
    expect(e.availableAmount, 500000);
    expect(e.recentPayoutRequests.single.status, PayoutStatus.transferred);
  });

  test('CaregiverPayoutRequest parses request + masked account', () {
    final r = CaregiverPayoutRequest.fromJson({
      'id': 'pr1',
      'caregiverId': 'cg1',
      'payoutAccountId': 'pa1',
      'amount': 300000,
      'status': 'REQUESTED',
      'requestedAt': '2026-01-20T00:00:00.000Z',
      'processedAt': null,
      'payoutAccount': {
        'id': 'pa1',
        'caregiverId': 'cg1',
        'type': 'MOBILE_WALLET',
        'provider': 'JazzCash',
        'accountTitle': 'Ali',
        'accountNumber': '******4321',
        'createdAt': '2026-01-01T00:00:00.000Z',
        'updatedAt': '2026-01-01T00:00:00.000Z',
      },
    });
    expect(r.request.amount, 300000);
    expect(r.request.status, PayoutStatus.requested);
    expect(r.payoutAccount.type, PayoutAccountType.mobileWallet);
    expect(r.payoutAccount.accountNumber, '******4321');
  });

  test('SafetyIncidentRow parses enums', () {
    final s = SafetyIncidentRow.fromJson({
      'id': 'si1',
      'visitId': 'v1',
      'reportedById': 'cg1',
      'source': 'CAREGIVER_REPORT',
      'description': 'Aggressive relative',
      'priority': 'HIGH',
      'status': 'OPEN',
      'assignedAdminId': null,
      'resolvedAt': null,
      'createdAt': '2026-02-01T00:00:00.000Z',
      'updatedAt': '2026-02-01T00:00:00.000Z',
    });
    expect(s.source, IncidentSource.caregiverReport);
    expect(s.priority, IncidentPriority.high);
    expect(s.status, IncidentStatus.open);
  });

  test('AppNotification parses channel/status/payload', () {
    final n = AppNotification.fromJson({
      'id': 'n1',
      'userId': 'u1',
      'channel': 'PUSH',
      'event': 'BOOKING_REQUESTED',
      'payload': {'bookingId': 'bk1'},
      'status': 'SENT',
      'title': 'New request',
      'body': 'You have a new booking',
      'sentAt': '2026-02-01T00:00:00.000Z',
      'readAt': null,
      'createdAt': '2026-02-01T00:00:00.000Z',
    });
    expect(n.channel, NotificationChannel.push);
    expect(n.status, NotificationStatus.sent);
    expect(n.payload['bookingId'], 'bk1');
    expect(n.readAt, isNull);
  });

  test('Paginated wraps items via the element parser', () {
    final page = Paginated.fromJson({
      'items': [
        {
          'id': 'si1',
          'visitId': null,
          'reportedById': 'cg1',
          'source': 'SOS',
          'description': 'x',
          'priority': 'CRITICAL',
          'status': 'IN_REVIEW',
          'assignedAdminId': null,
          'resolvedAt': null,
          'createdAt': '2026-02-01T00:00:00.000Z',
          'updatedAt': '2026-02-01T00:00:00.000Z',
        }
      ],
      'page': 1,
      'limit': 20,
      'total': 1,
    }, SafetyIncidentRow.fromJson);
    expect(page.total, 1);
    expect(page.items.single.priority, IncidentPriority.critical);
  });
}
