import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/network/api_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/toast.dart';
import '../../calling/call_controller.dart';
import '../data/teleconsult_api.dart';
import '../domain/teleconsult_models.dart';

/// Customer teleconsultation detail room — mirrors web
/// `/customer/teleconsultations/[id]`.
class CustomerTeleconsultDetailScreen extends ConsumerStatefulWidget {
  const CustomerTeleconsultDetailScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<CustomerTeleconsultDetailScreen> createState() =>
      _CustomerTeleconsultDetailScreenState();
}

class _CustomerTeleconsultDetailScreenState
    extends ConsumerState<CustomerTeleconsultDetailScreen> {
  TeleconsultDetail? _detail;
  List<TeleconsultChatMessage> _messages = const [];
  bool _loading = true;
  String? _error;
  bool _busy = false;

  final _chatCtrl = TextEditingController();
  final _commentCtrl = TextEditingController();
  int _overallRating = 5;
  int _clarityRating = 5;
  int _callQualityRating = 5;
  bool _receivedPrescription = true;

  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _load();
    _pollTimer = Timer.periodic(const Duration(seconds: 6), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _chatCtrl.dispose();
    _commentCtrl.dispose();
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() { _loading = true; _error = null; });
    try {
      final api = ref.read(customerTeleconsultApiProvider);
      final results = await Future.wait([
        api.getById(widget.id),
        api.listMessages(widget.id),
      ]);
      if (!mounted) return;
      setState(() {
        _detail = results[0] as TeleconsultDetail;
        _messages = results[1] as List<TeleconsultChatMessage>;
        _loading = false;
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      if (!silent) setState(() { _error = e.message; _loading = false; });
    } catch (e) {
      if (!mounted) return;
      if (!silent) setState(() { _error = e.toString(); _loading = false; });
    }
  }

  Future<void> _joinVideoCall(TeleconsultDetail tc) async {
    await ref.read(callControllerProvider.notifier).startTeleconsultCall(
          teleconsultationId: tc.id,
          calleeId: tc.doctorUserId.isNotEmpty ? tc.doctorUserId : null,
          peerName: tc.formattedDoctorName,
          video: true,
        );
  }

  Future<void> _cancel(TeleconsultDetail tc) async {
    setState(() => _busy = true);
    try {
      await ref
          .read(customerTeleconsultApiProvider)
          .cancel(tc.id, reason: 'Cancelled by customer');
      if (!mounted) return;
      AppToast.show(context, 'Teleconsultation cancelled.');
      await _load(silent: true);
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sendChat(TeleconsultDetail tc) async {
    final body = _chatCtrl.text.trim();
    if (body.isEmpty) return;
    _chatCtrl.clear();
    try {
      await ref.read(customerTeleconsultApiProvider).sendMessage(tc.id, body);
      await _load(silent: true);
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    }
  }

  Future<void> _submitReview(TeleconsultDetail tc) async {
    setState(() => _busy = true);
    try {
      await ref.read(customerTeleconsultApiProvider).submitReview(
            tc.id,
            overallRating: _overallRating,
            clarityRating: _clarityRating,
            callQualityRating: _callQualityRating,
            receivedPrescription: _receivedPrescription,
            comment: _commentCtrl.text.trim().isEmpty
                ? null
                : _commentCtrl.text.trim(),
          );
      if (!mounted) return;
      AppToast.show(context, 'Thank you! Your review has been submitted.');
      await _load(silent: true);
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openPrescription(TeleconsultDetail tc) async {
    final url = ref.read(customerTeleconsultApiProvider).prescriptionUrl(tc.id);
    final uri = Uri.tryParse(url);
    if (uri != null) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return AppScreen(
      title: 'Teleconsultation',
      showBack: true,
      onRefresh: () => _load(silent: true),
      child: _loading
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(Space.xl),
                child: CircularProgressIndicator(),
              ),
            )
          : _error != null || _detail == null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(Space.xl),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AppText(_error ?? 'Not found',
                            align: TextAlign.center, color: c.textMuted),
                        const SizedBox(height: Space.md),
                        AppButton(label: 'Retry', onPressed: _load),
                      ],
                    ),
                  ),
                )
              : _buildContent(_detail!, c),
    );
  }

  Widget _buildContent(TeleconsultDetail tc, dynamic c) {
    final canJoin = tc.status == 'CONFIRMED' ||
        tc.status == 'IN_CALL' ||
        tc.status == 'AWAITING_NOTES';
    final canCancel = tc.status == 'PENDING_PAYMENT' ||
        tc.status == 'REQUESTED' ||
        tc.status == 'CONFIRMED';
    final canReview = tc.customerReview == null &&
        (tc.status == 'COMPLETED' || tc.status == 'AWAITING_NOTES');
    final isReadOnly = tc.status == 'COMPLETED' ||
        tc.status == 'CANCELLED' ||
        tc.status == 'DECLINED';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Header card
        Container(
          padding: const EdgeInsets.all(Space.lg),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(Radii.card),
            border: Border.all(color: c.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: AppText(
                      '${tc.mode} · PMDC ${tc.doctorLicenseSnapshot}',
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.bold,
                      color: c.brand(700),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: Space.sm, vertical: 3),
                    decoration: BoxDecoration(
                      color: c.brand(50),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: AppText(
                      tc.status.replaceAll('_', ' '),
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.bold,
                      color: c.brand(700),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.xs),
              AppText(
                tc.formattedDoctorName,
                variant: TypeVariant.title,
                weight: AppFontWeight.extrabold,
              ),
              const SizedBox(height: 4),
              AppText(
                'Patient: ${tc.patientName} · PKR ${(tc.rateSnapshot / 100).round()}',
                variant: TypeVariant.small,
                color: c.textMuted,
              ),
              if (tc.chiefComplaint.isNotEmpty) ...[
                const SizedBox(height: 4),
                AppText(
                  'Symptoms: ${tc.chiefComplaint}',
                  variant: TypeVariant.caption,
                  color: c.textMuted,
                ),
              ],
              const SizedBox(height: Space.md),
              if (canJoin)
                AppButton(
                  label: tc.callLogsCount > 0
                      ? 'Rejoin Video Call'
                      : 'Join Video Call',
                  icon: LucideIcons.video,
                  block: true,
                  onPressed: () => _joinVideoCall(tc),
                ),
              if (tc.clinicalRecord != null) ...[
                const SizedBox(height: Space.sm),
                AppButton(
                  label: 'Download Prescription PDF',
                  icon: LucideIcons.download,
                  variant: ButtonVariant.secondary,
                  block: true,
                  onPressed: () => _openPrescription(tc),
                ),
              ],
              if (canCancel) ...[
                const SizedBox(height: Space.sm),
                AppButton(
                  label: 'Cancel Teleconsultation',
                  variant: ButtonVariant.ghost,
                  block: true,
                  loading: _busy,
                  onPressed: _busy ? null : () => _cancel(tc),
                ),
              ],
            ],
          ),
        ),

        // Clinical Record & Prescription
        if (tc.clinicalRecord != null) ...[
          const SizedBox(height: Space.lg),
          _ClinicalRecordCard(record: tc.clinicalRecord!),
        ],

        // Review card
        if (canReview) ...[
          const SizedBox(height: Space.lg),
          Container(
            padding: const EdgeInsets.all(Space.lg),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(Radii.card),
              border: Border.all(color: c.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const AppText(
                  'Rate your Teleconsultation',
                  variant: TypeVariant.lead,
                  weight: AppFontWeight.bold,
                ),
                const SizedBox(height: Space.md),
                _StarRow(
                  label: 'Overall experience',
                  value: _overallRating,
                  onChanged: (v) => setState(() => _overallRating = v),
                ),
                const SizedBox(height: Space.sm),
                _StarRow(
                  label: 'Doctor clarity',
                  value: _clarityRating,
                  onChanged: (v) => setState(() => _clarityRating = v),
                ),
                const SizedBox(height: Space.sm),
                _StarRow(
                  label: 'Video call quality',
                  value: _callQualityRating,
                  onChanged: (v) => setState(() => _callQualityRating = v),
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const AppText(
                    'Received clear prescription / advice',
                    variant: TypeVariant.small,
                  ),
                  value: _receivedPrescription,
                  onChanged: (v) => setState(() => _receivedPrescription = v),
                ),
                AppTextField(
                  controller: _commentCtrl,
                  hint: 'Optional feedback...',
                  maxLines: 2,
                ),
                const SizedBox(height: Space.md),
                AppButton(
                  label: 'Submit Review',
                  block: true,
                  loading: _busy,
                  onPressed: _busy ? null : () => _submitReview(tc),
                ),
              ],
            ),
          ),
        ],

        // Consultation Chat
        const SizedBox(height: Space.lg),
        Container(
          padding: const EdgeInsets.all(Space.lg),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(Radii.card),
            border: Border.all(color: c.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const AppText(
                'Consultation Chat',
                variant: TypeVariant.lead,
                weight: AppFontWeight.bold,
              ),
              const SizedBox(height: Space.sm),
              if (_messages.isEmpty)
                AppText(
                  'No messages yet.',
                  variant: TypeVariant.small,
                  color: c.textMuted,
                )
              else
                ..._messages.map((m) => Padding(
                      padding: const EdgeInsets.only(bottom: Space.sm),
                      child: Container(
                        padding: const EdgeInsets.all(Space.sm),
                        decoration: BoxDecoration(
                          color: c.surfaceMuted,
                          borderRadius: BorderRadius.circular(Radii.md),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppText(
                              m.senderName ?? 'Participant',
                              variant: TypeVariant.caption,
                              weight: AppFontWeight.bold,
                              color: c.brand(700),
                            ),
                            const SizedBox(height: 2),
                            AppText(m.body, variant: TypeVariant.small),
                          ],
                        ),
                      ),
                    )),
              if (!isReadOnly) ...[
                const SizedBox(height: Space.sm),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        controller: _chatCtrl,
                        hint: 'Send a message to doctor...',
                        onSubmitted: (_) => _sendChat(tc),
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    IconButton.filled(
                      onPressed: () => _sendChat(tc),
                      icon: const Icon(LucideIcons.send, size: 18),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.xxl),
      ],
    );
  }
}

class _ClinicalRecordCard extends StatelessWidget {
  const _ClinicalRecordCard({required this.record});
  final TeleconsultClinicalRecord record;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.brand(200)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(LucideIcons.lock, size: 16, color: c.brand(700)),
              const SizedBox(width: Space.xs),
              const AppText(
                'Consultation Notes & Prescription',
                variant: TypeVariant.lead,
                weight: AppFontWeight.bold,
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          AppText('Assessment',
              variant: TypeVariant.caption,
              weight: AppFontWeight.bold,
              color: c.textMuted),
          const SizedBox(height: 2),
          AppText(record.assessment, variant: TypeVariant.small),
          const SizedBox(height: Space.md),
          AppText('Doctor Notes & Advice',
              variant: TypeVariant.caption,
              weight: AppFontWeight.bold,
              color: c.textMuted),
          const SizedBox(height: 2),
          AppText(record.notes, variant: TypeVariant.small),
          if (record.medicines.isNotEmpty) ...[
            const SizedBox(height: Space.md),
            AppText('Prescribed Medicines (Rx)',
                variant: TypeVariant.caption,
                weight: AppFontWeight.bold,
                color: c.textMuted),
            const SizedBox(height: Space.xs),
            ...record.medicines.map((m) => Padding(
                  padding: const EdgeInsets.only(bottom: Space.xs),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(Space.sm),
                    decoration: BoxDecoration(
                      color: c.surfaceMuted,
                      borderRadius: BorderRadius.circular(Radii.md),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppText(
                          '${m.name} — ${m.dosage} (${m.frequency}${m.durationDays != null ? ', ${m.durationDays}d' : ''})',
                          variant: TypeVariant.small,
                          weight: AppFontWeight.bold,
                        ),
                        if ((m.instructions ?? '').isNotEmpty)
                          AppText(m.instructions!,
                              variant: TypeVariant.caption, color: c.textMuted),
                      ],
                    ),
                  ),
                )),
          ],
          if (record.labTests.isNotEmpty) ...[
            const SizedBox(height: Space.md),
            AppText('Recommended Lab Tests',
                variant: TypeVariant.caption,
                weight: AppFontWeight.bold,
                color: c.textMuted),
            const SizedBox(height: Space.xs),
            ...record.labTests.map((t) => AppText(
                  '• ${t.name}${(t.instructions ?? '').isNotEmpty ? ' — ${t.instructions}' : ''}',
                  variant: TypeVariant.small,
                )),
          ],
          if (record.escalatedInPerson) ...[
            const SizedBox(height: Space.md),
            Container(
              padding: const EdgeInsets.all(Space.sm),
              decoration: BoxDecoration(
                color: const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: const AppText(
                'Important: The doctor advised an in-person physical examination or ER evaluation.',
                variant: TypeVariant.caption,
                weight: AppFontWeight.semibold,
                color: Color(0xFF92400E),
              ),
            ),
          ],
          if (record.addendums.isNotEmpty) ...[
            const SizedBox(height: Space.md),
            AppText('Doctor Addendums',
                variant: TypeVariant.caption,
                weight: AppFontWeight.bold,
                color: c.textMuted),
            const SizedBox(height: Space.xs),
            ...record.addendums.map((a) => Padding(
                  padding: const EdgeInsets.only(bottom: Space.xs),
                  child: AppText('• ${a.content}', variant: TypeVariant.small),
                )),
          ],
        ],
      ),
    );
  }
}

class _StarRow extends StatelessWidget {
  const _StarRow({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  final String label;
  final int value;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: AppText(label, variant: TypeVariant.small)),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: List.generate(5, (i) {
            final star = i + 1;
            return GestureDetector(
              onTap: () => onChanged(star),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Icon(
                  LucideIcons.star,
                  size: 20,
                  color: star <= value
                      ? const Color(0xFFF59E0B)
                      : const Color(0xFFD1D5DB),
                ),
              ),
            );
          }),
        ),
      ],
    );
  }
}
