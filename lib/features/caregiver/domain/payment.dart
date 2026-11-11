import 'enums.dart';

/// POST /caregiver/payments/:id/confirm-cash — the updated Payment row
/// (`CaregiverPaymentRow` in caregiver.ts). Money fields are integer paisa.
class CaregiverPaymentRow {
  const CaregiverPaymentRow({
    required this.id,
    required this.visitId,
    required this.method,
    required this.status,
    required this.amount,
    required this.commissionAmount,
    required this.caregiverAmount,
    required this.gatewayRef,
    required this.paidAt,
    required this.payoutRequestId,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String visitId;
  final PaymentMethod method;
  final PaymentStatus status;
  final int amount;
  final int commissionAmount;
  final int caregiverAmount;
  final String? gatewayRef;
  final String? paidAt;
  final String? payoutRequestId;
  final String createdAt;
  final String updatedAt;

  factory CaregiverPaymentRow.fromJson(Map<String, dynamic> j) =>
      CaregiverPaymentRow(
        id: j['id'] as String,
        visitId: j['visitId'] as String,
        method: PaymentMethod.fromWire(j['method'] as String),
        status: PaymentStatus.fromWire(j['status'] as String),
        amount: j['amount'] as int,
        commissionAmount: j['commissionAmount'] as int,
        caregiverAmount: j['caregiverAmount'] as int,
        gatewayRef: j['gatewayRef'] as String?,
        paidAt: j['paidAt'] as String?,
        payoutRequestId: j['payoutRequestId'] as String?,
        createdAt: j['createdAt'] as String,
        updatedAt: j['updatedAt'] as String,
      );
}
