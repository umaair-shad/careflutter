import 'package:flutter_test/flutter_test.dart';
import 'package:caresaath/features/customer/domain/address.dart';
import 'package:caresaath/features/customer/domain/booking.dart';
import 'package:caresaath/features/customer/domain/caregiver_directory.dart';
import 'package:caresaath/features/customer/domain/customer_enums.dart';
import 'package:caresaath/features/customer/domain/dispute.dart';
import 'package:caresaath/features/customer/domain/medical_order.dart';
import 'package:caresaath/features/customer/domain/notification.dart';
import 'package:caresaath/features/customer/domain/pagination.dart';
import 'package:caresaath/features/customer/domain/patient.dart';
import 'package:caresaath/features/customer/domain/payment.dart';
import 'package:caresaath/features/customer/domain/safety.dart';
import 'package:caresaath/features/customer/domain/visit.dart';

void main() {
  test('CaregiverSearchItem parses nested serviceArea and user', () {
    final c = CaregiverSearchItem.fromJson({
      'id': 'cg1',
      'specialty': 'NURSING',
      'ratePerVisit': 150000,
      'experienceYears': null,
      'bio': null,
      'ratingAverage': '4.80',
      'ratingCount': 12,
      'serviceArea': {
        'cities': ['Lahore', 'Karachi']
      },
      'user': {'fullName': 'Nurse Ayesha'},
      'photoUrl': null,
      'badge': 'GOLD',
    });

    expect(c.id, 'cg1');
    expect(c.specialty, 'NURSING');
    expect(c.ratePerVisit, 150000);
    expect(c.experienceYears, isNull);
    expect(c.ratingAverage, '4.80');
    expect(c.serviceArea.cities, ['Lahore', 'Karachi']);
    expect(c.user.fullName, 'Nurse Ayesha');
    expect(c.badge, 'GOLD');
  });

  test('PublicCaregiver carries its search item plus availability', () {
    final p = PublicCaregiver.fromJson({
      'id': 'cg1',
      'specialty': 'DOCTOR',
      'ratePerVisit': 300000,
      'ratingAverage': '5.00',
      'ratingCount': 3,
      'serviceArea': {'cities': <String>[]},
      'user': {'fullName': 'Dr Khan'},
      'licenseNumber': 'PMDC-123',
      'licenseBody': 'PMDC',
      'createdAt': '2024-01-01T00:00:00.000Z',
      'availabilityRules': [
        {'dayOfWeek': 1, 'startTime': '09:00', 'endTime': '17:00'}
      ],
    });

    expect(p.caregiver.user.fullName, 'Dr Khan');
    expect(p.licenseBody, 'PMDC');
    expect(p.availabilityRules.single.dayOfWeek, 1);
    expect(p.availabilityRules.single.startTime, '09:00');
  });

  test('Paginated maps items with the supplied parser', () {
    final page = Paginated.fromJson({
      'items': [
        {'id': 'a', 'label': 'Home'},
        {'id': 'b', 'label': 'Office'},
      ],
      'page': 1,
      'limit': 20,
      'total': 2,
    }, Address.fromJson);

    expect(page.total, 2);
    expect(page.page, 1);
    expect(page.items.map((e) => e.label), ['Home', 'Office']);
  });

  test('Address and AddressInput round-trip the key fields', () {
    final a = Address.fromJson({
      'id': 'ad1',
      'userId': 'u1',
      'label': 'Home',
      'addressLine': '12 Mall Rd',
      'city': 'Lahore',
      'latitude': '31.56000000',
      'longitude': '74.33000000',
      'createdAt': 't',
      'updatedAt': 't',
    });
    expect(a.label, 'Home');
    expect(a.latitude, '31.56000000');

    final body = const AddressInput(
      addressLine: '12 Mall Rd',
      city: 'Lahore',
      latitude: '31.56',
      longitude: '74.33',
    ).toJson();
    expect(body.containsKey('label'), isFalse); // null omitted
    expect(body['addressLine'], '12 Mall Rd');
  });

  test('PatientProfile parses relationship and nullable medicalContext', () {
    final p = PatientProfile.fromJson({
      'id': 'p1',
      'ownerUserId': 'u1',
      'name': 'Dadi',
      'relationship': 'FAMILY_MEMBER',
      'dateOfBirth': '1950-05-01',
      'gender': 'F',
      'medicalContext': null,
      'createdAt': 't',
      'updatedAt': 't',
    });
    expect(p.relationship, 'FAMILY_MEMBER');
    expect(p.dateOfBirth, '1950-05-01');
    expect(p.medicalContext, isNull);
  });

  test('PatientInput.toJson maps the enum relationship to its wire value', () {
    final body = const PatientInput(
      name: 'Dadi',
      relationship: PatientRelation.familyMember,
    ).toJson();
    expect(body['name'], 'Dadi');
    expect(body['relationship'], 'FAMILY_MEMBER');
    expect(body.containsKey('gender'), isFalse);
  });

  test('BookingDetail parses base booking, visits and nested refs', () {
    final b = BookingDetail.fromJson({
      'id': 'bk1',
      'customerId': 'cu1',
      'patientId': 'p1',
      'caregiverId': 'cg1',
      'addressId': 'ad1',
      'type': 'RECURRING',
      'recurrenceRule': {
        'weekdays': [1, 3, 5],
        'startDate': '2024-02-01',
        'endDate': '2024-02-28',
      },
      'startDate': '2024-02-01',
      'endDate': '2024-02-28',
      'timeWindowStart': '09:00',
      'timeWindowEnd': '11:00',
      'serviceType': 'NURSING',
      'rateSnapshot': 150000,
      'promoCodeId': null,
      'discountAmount': 0,
      'status': 'CONFIRMED',
      'respondBy': 't',
      'createdAt': 't',
      'updatedAt': 't',
      'visits': [
        {
          'id': 'v1',
          'bookingId': 'bk1',
          'scheduledDate': '2024-02-01',
          'timeWindowStart': '09:00',
          'timeWindowEnd': '11:00',
          'status': 'REQUESTED',
          'createdAt': 't',
          'updatedAt': 't',
        }
      ],
      'patient': {'id': 'p1', 'name': 'Dadi', 'relationship': 'FAMILY_MEMBER'},
      'address': {
        'id': 'ad1',
        'userId': 'cu1',
        'addressLine': '12 Mall Rd',
        'city': 'Lahore',
        'latitude': '31.5',
        'longitude': '74.3',
        'createdAt': 't',
        'updatedAt': 't',
      },
      'caregiver': {
        'id': 'cg1',
        'specialty': 'NURSING',
        'userId': 'cgu1',
        // Backend exposes Prisma Decimal as a JSON string.
        'ratingAverage': '4.80',
        'ratingCount': 3,
        'user': {'fullName': 'Ayesha', 'photoKey': 'cg-key'},
        'photoUrl': 'https://cdn.example.com/avatar.jpg',
      },
      'prescriptions': [
        {
          'id': 'pr1',
          'mimeType': 'application/pdf',
          'sizeBytes': 2048,
          'createdAt': 't',
          'uploadedById': 'cu1',
        }
      ],
    });

    expect(b.booking.status, 'CONFIRMED');
    expect(b.booking.type, 'RECURRING');
    expect(b.booking.recurrenceRule!.weekdays, [1, 3, 5]);
    expect(b.booking.rateSnapshot, 150000);
    expect(b.visits.single.id, 'v1');
    expect(b.patient.relationship, 'FAMILY_MEMBER');
    expect(b.address.city, 'Lahore');
    expect(b.caregiver.userId, 'cgu1');
    expect(b.caregiver.ratingAverage, 4.8);
    expect(b.caregiver.ratingCount, 3);
    expect(b.caregiver.fullName, 'Ayesha');
    expect(b.caregiver.photoUrl, 'https://cdn.example.com/avatar.jpg');
    expect(b.prescriptions.single.sizeBytes, 2048);
  });

  test('CustomerVisitDetail composes visit, booking, history and review', () {
    final v = CustomerVisitDetail.fromJson({
      'id': 'v1',
      'bookingId': 'bk1',
      'scheduledDate': '2024-02-01',
      'timeWindowStart': '09:00',
      'timeWindowEnd': '11:00',
      'status': 'COMPLETED',
      'checkInMethod': 'GPS',
      'createdAt': 't',
      'updatedAt': 't',
      'booking': {
        'id': 'bk1',
        'customerId': 'cu1',
        'patientId': 'p1',
        'caregiverId': 'cg1',
        'addressId': 'ad1',
        'type': 'SINGLE',
        'startDate': '2024-02-01',
        'endDate': '2024-02-01',
        'timeWindowStart': '09:00',
        'timeWindowEnd': '11:00',
        'serviceType': 'NURSING',
        'rateSnapshot': 150000,
        'discountAmount': 0,
        'status': 'COMPLETED',
        'respondBy': 't',
        'createdAt': 't',
        'updatedAt': 't',
        'patient': {
          'id': 'p1',
          'ownerUserId': 'cu1',
          'name': 'Dadi',
          'relationship': 'FAMILY_MEMBER',
          'createdAt': 't',
          'updatedAt': 't',
        },
        'address': {
          'id': 'ad1',
          'userId': 'cu1',
          'addressLine': '12 Mall Rd',
          'city': 'Lahore',
          'latitude': '31.5',
          'longitude': '74.3',
          'createdAt': 't',
          'updatedAt': 't',
        },
        'prescriptions': <dynamic>[],
        'customer': {'id': 'cu1', 'phone': '+92300', 'fullName': 'Sara'},
      },
      'statusHistory': [
        {
          'id': 'h1',
          'visitId': 'v1',
          'fromStatus': null,
          'toStatus': 'REQUESTED',
          'actorId': null,
          'at': 't',
        }
      ],
      'note': null,
      'review': {
        'id': 'r1',
        'visitId': 'v1',
        'customerId': 'cu1',
        'caregiverId': 'cg1',
        'rating': 5,
        'comment': 'Great',
        'createdAt': 't',
        'updatedAt': 't',
      },
      'payments': [
        {
          'id': 'pay1',
          'method': 'CASH',
          'status': 'PAID',
          'amount': 150000,
          'caregiverAmount': 135000,
          'paidAt': 't',
        }
      ],
    });

    expect(v.visit.status, 'COMPLETED');
    expect(v.visit.checkInMethod, 'GPS');
    expect(v.booking.booking.serviceType, 'NURSING');
    expect(v.booking.customer.fullName, 'Sara');
    expect(v.statusHistory.single.toStatus, 'REQUESTED');
    expect(v.note, isNull);
    expect(v.review!.rating, 5);
    expect(v.payments!.single.method, 'CASH');
  });

  test('CustomerPaymentWithVisit parses payment, payoutRequest and visit', () {
    final p = CustomerPaymentWithVisit.fromJson({
      'id': 'pay1',
      'visitId': 'v1',
      'method': 'CARD',
      'status': 'PAID',
      'amount': 150000,
      'commissionAmount': 15000,
      'caregiverAmount': 135000,
      'gatewayRef': 'ch_123',
      'paidAt': 't',
      'customerConfirmedAt': null,
      'caregiverConfirmedAt': null,
      'confirmationNote': null,
      'payoutRequestId': null,
      'createdAt': 't',
      'updatedAt': 't',
      'payoutRequest': {'id': 'po1', 'status': 'TRANSFERRED'},
      'visit': {
        'id': 'v1',
        'bookingId': 'bk1',
        'scheduledDate': '2024-02-01',
        'timeWindowStart': '09:00',
        'timeWindowEnd': '11:00',
        'status': 'COMPLETED',
        'createdAt': 't',
        'updatedAt': 't',
        'booking': {
          'id': 'bk1',
          'customerId': 'cu1',
          'patientId': 'p1',
          'caregiverId': 'cg1',
          'addressId': 'ad1',
          'type': 'SINGLE',
          'startDate': '2024-02-01',
          'endDate': '2024-02-01',
          'timeWindowStart': '09:00',
          'timeWindowEnd': '11:00',
          'serviceType': 'NURSING',
          'rateSnapshot': 150000,
          'discountAmount': 0,
          'status': 'COMPLETED',
          'respondBy': 't',
          'createdAt': 't',
          'updatedAt': 't',
          'patient': {'id': 'p1', 'name': 'Dadi'},
          'customer': {'id': 'cu1', 'phone': '+92300', 'fullName': 'Sara'},
        },
      },
    });

    expect(p.payment.method, 'CARD');
    expect(p.payment.amount, 150000);
    expect(p.payoutRequest!.status, 'TRANSFERRED');
    expect(p.visit.visit.status, 'COMPLETED');
    expect(p.visit.booking.patient.name, 'Dadi');
    expect(p.visit.booking.customer.fullName, 'Sara');
  });

  test('InitiatePaymentResult handles both the cash and gateway shapes', () {
    final cash = InitiatePaymentResult.fromJson({
      'id': 'pay1',
      'visitId': 'v1',
      'method': 'CASH',
      'status': 'PENDING',
      'amount': 150000,
      'commissionAmount': 15000,
      'caregiverAmount': 135000,
      'createdAt': 't',
      'updatedAt': 't',
    });
    expect(cash.requiresCheckout, isFalse);
    expect(cash.payment.method, 'CASH');

    final gateway = InitiatePaymentResult.fromJson({
      'payment': {
        'id': 'pay2',
        'visitId': 'v1',
        'method': 'CARD',
        'status': 'PENDING',
        'amount': 150000,
        'commissionAmount': 15000,
        'caregiverAmount': 135000,
        'createdAt': 't',
        'updatedAt': 't',
      },
      'checkoutUrl': 'https://checkout.stripe.com/x',
    });
    expect(gateway.requiresCheckout, isTrue);
    expect(gateway.checkoutUrl, 'https://checkout.stripe.com/x');
    expect(gateway.payment.method, 'CARD');
  });

  test('MedicalOrder parses medicines and lab tests', () {
    final m = MedicalOrder.fromJson({
      'id': 'mo1',
      'visitId': 'v1',
      'doctorId': 'd1',
      'patientId': 'p1',
      'diagnosis': 'Flu',
      'medicines': [
        {'name': 'Paracetamol', 'dosage': '500mg', 'frequency': 'BD'}
      ],
      'labTests': [
        {'name': 'CBC', 'instructions': 'Fasting'}
      ],
      'createdAt': 't',
    });
    expect(m.diagnosis, 'Flu');
    expect(m.medicines.single.name, 'Paracetamol');
    expect(m.medicines.single.dosage, '500mg');
    expect(m.labTests.single.name, 'CBC');
  });

  test('DisputeRow parses status and nullable resolution', () {
    final d = DisputeRow.fromJson({
      'id': 'd1',
      'visitId': 'v1',
      'raisedById': 'cu1',
      'againstUserId': 'cg1',
      'description': 'No show',
      'status': 'OPEN',
      'resolutionNote': null,
      'resolvedById': null,
      'resolvedAt': null,
      'createdAt': 't',
      'updatedAt': 't',
    });
    expect(d.status, 'OPEN');
    expect(d.resolutionNote, isNull);
  });

  test('AppNotification exposes readAt via isRead and keeps payload', () {
    final unread = AppNotification.fromJson({
      'id': 'n1',
      'userId': 'u1',
      'channel': 'PUSH',
      'event': 'BOOKING_CONFIRMED',
      'payload': {'bookingId': 'bk1'},
      'status': 'SENT',
      'title': 'Booking confirmed',
      'body': 'Your booking is confirmed',
      'sentAt': 't',
      'readAt': null,
      'createdAt': 't',
    });
    expect(unread.isRead, isFalse);
    expect(unread.payload['bookingId'], 'bk1');

    final read = AppNotification.fromJson({
      'id': 'n2',
      'userId': 'u1',
      'channel': 'PUSH',
      'event': 'X',
      'payload': <String, dynamic>{},
      'status': 'SENT',
      'sentAt': 't',
      'readAt': 't',
      'createdAt': 't',
    });
    expect(read.isRead, isTrue);
  });

  test('SosResult wraps the created incident', () {
    final s = SosResult.fromJson({
      'incident': {
        'id': 'i1',
        'visitId': 'v1',
        'reportedById': 'cu1',
        'source': 'SOS',
        'description': 'Emergency',
        'priority': 'CRITICAL',
        'status': 'OPEN',
        'assignedAdminId': null,
        'resolvedAt': null,
        'createdAt': 't',
        'updatedAt': 't',
      },
      'notifiedAdmins': 2,
      'notifiedContacts': 3,
    });
    expect(s.incident.priority, 'CRITICAL');
    expect(s.incident.visitId, 'v1');
    expect(s.notifiedAdmins, 2);
    expect(s.notifiedContacts, 3);
  });

  test('Visit parses nullable check-in fields', () {
    final v = Visit.fromJson({
      'id': 'v1',
      'bookingId': 'bk1',
      'scheduledDate': '2024-02-01',
      'timeWindowStart': '09:00',
      'timeWindowEnd': '11:00',
      'status': 'EN_ROUTE',
      'enRouteAt': 't',
      'checkInAt': null,
      'createdAt': 't',
      'updatedAt': 't',
    });
    expect(v.status, 'EN_ROUTE');
    expect(v.enRouteAt, 't');
    expect(v.checkInAt, isNull);
  });

  test('enum wire values and tolerant parsing', () {
    expect(Specialty.postSurgeryCare.wire, 'POST_SURGERY_CARE');
    expect(PaymentMethod.from('CARD'), PaymentMethod.card);
    expect(PaymentStatus.from('PAID'), PaymentStatus.paid);
    expect(BookingStatus.from('CONFIRMED'), BookingStatus.confirmed);
    expect(Specialty.from('UNKNOWN'), isNull);
    expect(Specialty.from(null), isNull);
  });
}
