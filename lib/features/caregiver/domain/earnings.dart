import 'enums.dart';

/// A masked payout account (`PayoutAccount` in core.ts).
class PayoutAccount {
  const PayoutAccount({
    required this.id,
    required this.caregiverId,
    required this.type,
    required this.provider,
    required this.accountTitle,
    required this.accountNumber,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String caregiverId;
  final PayoutAccountType type;
  final String provider;
  final String accountTitle;

  /// Masked by the API, e.g. "******4321".
  final String accountNumber;
  final String createdAt;
  final String updatedAt;

  factory PayoutAccount.fromJson(Map<String, dynamic> j) => PayoutAccount(
        id: j['id'] as String? ?? '',
        caregiverId: j['caregiverId'] as String? ?? '',
        type: PayoutAccountType.fromWire(
            (j['type'] as String?) ?? 'MOBILE_WALLET'),
        provider: j['provider'] as String? ?? '',
        accountTitle: j['accountTitle'] as String? ?? '',
        accountNumber: j['accountNumber'] as String? ?? '',
        createdAt: j['createdAt'] as String? ?? '',
        updatedAt: j['updatedAt'] as String? ?? '',
      );
}

/// A payout request row (`PayoutRequestRow` in caregiver.ts). Amount is paisa.
class PayoutRequestRow {
  const PayoutRequestRow({
    required this.id,
    required this.caregiverId,
    required this.payoutAccountId,
    required this.amount,
    this.grossAmount = 0,
    this.commissionDeducted = 0,
    this.isAutomatic = false,
    required this.status,
    required this.requestedAt,
    required this.processedAt,
    required this.transferredAt,
    required this.caregiverConfirmedAt,
    required this.issueReportedAt,
    required this.issueNote,
    required this.transferReference,
    required this.rejectionReason,
    required this.note,
  });

  final String id;
  final String caregiverId;
  final String payoutAccountId;
  final int amount;
  final int grossAmount;
  final int commissionDeducted;
  final bool isAutomatic;
  final PayoutStatus status;
  final String requestedAt;
  final String? processedAt;
  final String? transferredAt;
  final String? caregiverConfirmedAt;

  /// Set when the caregiver reports a TRANSFERRED payout as not received.
  final String? issueReportedAt;
  final String? issueNote;

  /// The bank/wallet transfer reference the admin recorded when sending the money.
  final String? transferReference;

  /// Why a payout was REJECTED (admin-supplied).
  final String? rejectionReason;

  /// Admin settlement remarks / notes.
  final String? note;

  factory PayoutRequestRow.fromJson(Map<String, dynamic> j) => PayoutRequestRow(
        id: j['id'] as String? ?? '',
        caregiverId: j['caregiverId'] as String? ?? '',
        payoutAccountId: j['payoutAccountId'] as String? ?? '',
        amount: (j['amount'] as num?)?.toInt() ?? 0,
        grossAmount: (j['grossAmount'] as num?)?.toInt() ?? 0,
        commissionDeducted: (j['commissionDeducted'] as num?)?.toInt() ?? 0,
        isAutomatic: j['isAutomatic'] as bool? ?? false,
        status: PayoutStatus.fromWire((j['status'] as String?) ?? 'REQUESTED'),
        requestedAt: j['requestedAt'] as String? ?? '',
        processedAt: j['processedAt'] as String?,
        transferredAt: j['transferredAt'] as String?,
        caregiverConfirmedAt: j['caregiverConfirmedAt'] as String?,
        issueReportedAt: j['issueReportedAt'] as String?,
        issueNote: j['issueNote'] as String?,
        transferReference: j['transferReference'] as String?,
        rejectionReason: j['rejectionReason'] as String?,
        note: j['note'] as String?,
      );
}

/// GET /caregiver/payouts item — a payout request with its account
/// (`CaregiverPayoutRequest`).
class CaregiverPayoutRequest {
  const CaregiverPayoutRequest({
    required this.request,
    required this.payoutAccount,
  });

  final PayoutRequestRow request;
  final PayoutAccount payoutAccount;

  factory CaregiverPayoutRequest.fromJson(Map<String, dynamic> j) =>
      CaregiverPayoutRequest(
        request: PayoutRequestRow.fromJson(j),
        payoutAccount: PayoutAccount.fromJson(
          (j['payoutAccount'] as Map<String, dynamic>?) ?? const {},
        ),
      );
}

/// GET /caregiver/earnings (`Earnings`). All money fields are integer paisa.
class Earnings {
  const Earnings({
    required this.availableAmount,
    required this.availableCount,
    required this.pendingAmount,
    required this.pendingCount,
    required this.lifetimeEarnings,
    required this.lifetimeCommission,
    required this.lifetimeVisits,
    this.owedCommissionAmount = 0,
    this.owedCommissionCount = 0,
    this.cashCollectedAmount = 0,
    this.cashCollectedCount = 0,
    this.autoReleaseDelayMinutes = 15,
    required this.recentPayoutRequests,
  });

  final int availableAmount;
  final int availableCount;
  final int pendingAmount;
  final int pendingCount;
  final int lifetimeEarnings;
  final int lifetimeCommission;
  final int lifetimeVisits;
  final int owedCommissionAmount;
  final int owedCommissionCount;
  final int cashCollectedAmount;
  final int cashCollectedCount;
  final int autoReleaseDelayMinutes;
  final List<PayoutRequestRow> recentPayoutRequests;

  factory Earnings.fromJson(Map<String, dynamic> j) => Earnings(
        availableAmount: (j['availableAmount'] as num?)?.toInt() ?? 0,
        availableCount: (j['availableCount'] as num?)?.toInt() ?? 0,
        pendingAmount: (j['pendingAmount'] as num?)?.toInt() ?? 0,
        pendingCount: (j['pendingCount'] as num?)?.toInt() ?? 0,
        lifetimeEarnings: (j['lifetimeEarnings'] as num?)?.toInt() ?? 0,
        lifetimeCommission: (j['lifetimeCommission'] as num?)?.toInt() ?? 0,
        lifetimeVisits: (j['lifetimeVisits'] as num?)?.toInt() ?? 0,
        owedCommissionAmount: (j['owedCommissionAmount'] as num?)?.toInt() ?? 0,
        owedCommissionCount: (j['owedCommissionCount'] as num?)?.toInt() ?? 0,
        cashCollectedAmount: (j['cashCollectedAmount'] as num?)?.toInt() ?? 0,
        cashCollectedCount: (j['cashCollectedCount'] as num?)?.toInt() ?? 0,
        autoReleaseDelayMinutes:
            (j['autoReleaseDelayMinutes'] as num?)?.toInt() ?? 15,
        recentPayoutRequests:
            ((j['recentPayoutRequests'] as List<dynamic>?) ?? const [])
                .map((e) => PayoutRequestRow.fromJson(e as Map<String, dynamic>))
                .toList(),
      );
}

/// POST /caregiver/payout-accounts body (`PayoutAccountInput`).
class PayoutAccountInput {
  const PayoutAccountInput({
    required this.type,
    required this.provider,
    required this.accountTitle,
    required this.accountNumber,
  });

  final PayoutAccountType type;
  final String provider;
  final String accountTitle;
  final String accountNumber;

  Map<String, dynamic> toJson() => {
        'type': type.wire,
        'provider': provider,
        'accountTitle': accountTitle,
        'accountNumber': accountNumber,
      };
}

/// PATCH /caregiver/payout-accounts/:id body — a partial [PayoutAccountInput].
class UpdatePayoutAccountInput {
  const UpdatePayoutAccountInput({
    this.type,
    this.provider,
    this.accountTitle,
    this.accountNumber,
  });

  final PayoutAccountType? type;
  final String? provider;
  final String? accountTitle;
  final String? accountNumber;

  Map<String, dynamic> toJson() => {
        if (type != null) 'type': type!.wire,
        if (provider != null) 'provider': provider,
        if (accountTitle != null) 'accountTitle': accountTitle,
        if (accountNumber != null) 'accountNumber': accountNumber,
      };
}
