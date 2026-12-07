import 'booking.dart';
import 'refs.dart';
import 'visit.dart';

/// A payment for a visit (`CustomerPayment`). Money fields are integer paisa.
class CustomerPayment {
  const CustomerPayment({
    required this.id,
    required this.visitId,
    required this.method,
    required this.status,
    required this.amount,
    required this.commissionAmount,
    required this.caregiverAmount,
    this.gatewayRef,
    this.paidAt,
    this.customerConfirmedAt,
    this.caregiverConfirmedAt,
    this.confirmationNote,
    this.payoutRequestId,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String visitId;
  final String method; // PaymentMethod
  final String status; // PaymentStatus
  final int amount;
  final int commissionAmount;
  final int caregiverAmount;
  final String? gatewayRef;
  final String? paidAt;
  final String? customerConfirmedAt;
  final String? caregiverConfirmedAt;
  final String? confirmationNote;
  final String? payoutRequestId;
  final String createdAt;
  final String updatedAt;

  factory CustomerPayment.fromJson(Map<String, dynamic> j) => CustomerPayment(
        id: j['id'] as String,
        visitId: j['visitId'] as String? ?? '',
        method: j['method'] as String,
        status: j['status'] as String,
        amount: (j['amount'] as num?)?.toInt() ?? 0,
        commissionAmount: (j['commissionAmount'] as num?)?.toInt() ?? 0,
        caregiverAmount: (j['caregiverAmount'] as num?)?.toInt() ?? 0,
        gatewayRef: j['gatewayRef'] as String?,
        paidAt: j['paidAt'] as String?,
        customerConfirmedAt: j['customerConfirmedAt'] as String?,
        caregiverConfirmedAt: j['caregiverConfirmedAt'] as String?,
        confirmationNote: j['confirmationNote'] as String?,
        payoutRequestId: j['payoutRequestId'] as String?,
        createdAt: j['createdAt'] as String? ?? '',
        updatedAt: j['updatedAt'] as String? ?? '',
      );
}

/// The visit embedded on a [CustomerPaymentWithVisit]: a [Visit] plus a booking
/// carrying the patient and customer identity.
class PaymentBooking {
  const PaymentBooking({
    required this.booking,
    required this.patient,
    required this.customer,
  });

  final Booking booking;
  final PatientRef patient;
  final CustomerRef customer;

  factory PaymentBooking.fromJson(Map<String, dynamic> j) => PaymentBooking(
        booking: Booking.fromJson(j),
        patient: PatientRef.fromJson(j['patient'] as Map<String, dynamic>),
        customer: CustomerRef.fromJson(j['customer'] as Map<String, dynamic>),
      );
}

/// The `visit` relation on a [CustomerPaymentWithVisit].
class PaymentVisit {
  const PaymentVisit({required this.visit, required this.booking});

  final Visit visit;
  final PaymentBooking booking;

  factory PaymentVisit.fromJson(Map<String, dynamic> j) => PaymentVisit(
        visit: Visit.fromJson(j),
        booking: PaymentBooking.fromJson(j['booking'] as Map<String, dynamic>),
      );
}

/// GET `/customer/payments` item and GET `/customer/payments/:id`
/// (`CustomerPaymentWithVisit`): a [CustomerPayment] plus its payout request and
/// visit context.
class CustomerPaymentWithVisit {
  const CustomerPaymentWithVisit({
    required this.payment,
    this.payoutRequest,
    required this.visit,
  });

  final CustomerPayment payment;
  final PayoutRequestRef? payoutRequest;
  final PaymentVisit visit;

  factory CustomerPaymentWithVisit.fromJson(Map<String, dynamic> j) =>
      CustomerPaymentWithVisit(
        payment: CustomerPayment.fromJson(j),
        payoutRequest: j['payoutRequest'] == null
            ? null
            : PayoutRequestRef.fromJson(
                j['payoutRequest'] as Map<String, dynamic>),
        visit: PaymentVisit.fromJson(j['visit'] as Map<String, dynamic>),
      );
}

/// Signed HTML form payload for JazzCash Hosted Checkout (Bank Cards).
class HostedCheckoutForm {
  const HostedCheckoutForm({required this.actionUrl, required this.fields});

  final String actionUrl;
  final Map<String, String> fields;

  factory HostedCheckoutForm.fromJson(Map<String, dynamic> j) {
    final raw = (j['fields'] as Map<String, dynamic>?) ?? const {};
    return HostedCheckoutForm(
      actionUrl: j['actionUrl'] as String? ?? '',
      fields: raw.map((k, v) => MapEntry(k, v?.toString() ?? '')),
    );
  }
}

/// POST `/customer/payments` response (`InitiatePaymentResult`).
class InitiatePaymentResult {
  const InitiatePaymentResult({
    required this.payment,
    this.checkoutUrl,
    this.checkoutForm,
    this.pendingMessage,
  });

  final CustomerPayment payment;
  final String? checkoutUrl;
  final HostedCheckoutForm? checkoutForm;
  final String? pendingMessage;

  bool get requiresCheckout => checkoutUrl != null || checkoutForm != null;

  factory InitiatePaymentResult.fromJson(Map<String, dynamic> j) {
    if (j['payment'] is Map) {
      return InitiatePaymentResult(
        payment:
            CustomerPayment.fromJson(j['payment'] as Map<String, dynamic>),
        checkoutUrl: j['checkoutUrl'] as String?,
        checkoutForm: j['checkoutForm'] is Map
            ? HostedCheckoutForm.fromJson(
                j['checkoutForm'] as Map<String, dynamic>)
            : null,
        pendingMessage: j['pendingMessage'] as String?,
      );
    }
    return InitiatePaymentResult(payment: CustomerPayment.fromJson(j));
  }
}
