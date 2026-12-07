import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

/// Doctor teleconsultation room — mirrors web
/// `/caregiver/teleconsultations/[id]`.
class DoctorTeleconsultDetailScreen extends ConsumerStatefulWidget {
  const DoctorTeleconsultDetailScreen({super.key, required this.id});

  final String id;

  @override
  ConsumerState<DoctorTeleconsultDetailScreen> createState() =>
      _DoctorTeleconsultDetailScreenState();
}

class _DoctorTeleconsultDetailScreenState
    extends ConsumerState<DoctorTeleconsultDetailScreen> {
  TeleconsultDetail? _detail;
  List<TeleconsultChatMessage> _messages = const [];
  bool _loading = true;
  String? _error;
  bool _busy = false;

  final _chatCtrl = TextEditingController();
  final _complaintCtrl = TextEditingController();
  final _assessmentCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  final _followUpCtrl = TextEditingController();
  final _safetyNoteCtrl = TextEditingController();
  final _addendumCtrl = TextEditingController();

  final List<_MedDraft> _medicines = [];
  final List<_LabDraft> _labTests = [];

  bool _escalatedInPerson = false;
  int _callQualityRating = 5;
  String _outcome = 'COMPLETED_NORMALLY';
  bool _safetyFlag = false;
  bool _confirmedAppropriate = false;

  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _load();
    _pollTimer =
        Timer.periodic(const Duration(seconds: 6), (_) => _load(silent: true));
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _chatCtrl.dispose();
    _complaintCtrl.dispose();
    _assessmentCtrl.dispose();
    _notesCtrl.dispose();
    _followUpCtrl.dispose();
    _safetyNoteCtrl.dispose();
    _addendumCtrl.dispose();
    for (final m in _medicines) {
      m.dispose();
    }
    for (final l in _labTests) {
      l.dispose();
    }
    super.dispose();
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final api = ref.read(caregiverTeleconsultApiProvider);
      final results = await Future.wait([
        api.getById(widget.id),
        api.listMessages(widget.id),
      ]);
      if (!mounted) return;
      final tc = results[0] as TeleconsultDetail;
      if (_complaintCtrl.text.isEmpty && tc.chiefComplaint.isNotEmpty) {
        _complaintCtrl.text = tc.chiefComplaint;
      }
      setState(() {
        _detail = tc;
        _messages = results[1] as List<TeleconsultChatMessage>;
        _loading = false;
      });
    } on ApiError catch (e) {
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _error = e.message;
          _loading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      if (!silent) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  Future<void> _startVideoCall(TeleconsultDetail tc) async {
    await ref.read(callControllerProvider.notifier).startTeleconsultCall(
          teleconsultationId: tc.id,
          calleeId: tc.customerId,
          peerName: tc.patientName,
          video: true,
        );
  }

  Future<void> _endCallSession(TeleconsultDetail tc) async {
    setState(() => _busy = true);
    try {
      await ref.read(caregiverTeleconsultApiProvider).endCall(tc.id);
      if (!mounted) return;
      AppToast.show(
          context, 'Call marked ended. Complete clinical notes below.');
      await _load(silent: true);
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submitClinicalRecord(TeleconsultDetail tc) async {
    if (_assessmentCtrl.text.trim().isEmpty || _notesCtrl.text.trim().isEmpty) {
      AppToast.show(context, 'Assessment and clinical notes are required.',
          error: true);
      return;
    }
    if (!_confirmedAppropriate) {
      AppToast.show(
          context, 'Please confirm the completion attestation checkbox.',
          error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      final meds = _medicines
          .where((m) => m.name.text.trim().isNotEmpty)
          .map((m) => TeleconsultMedicine(
                name: m.name.text.trim(),
                dosage: m.dosage.text.trim(),
                frequency: m.frequency.text.trim(),
                durationDays: int.tryParse(m.days.text.trim()),
                instructions: m.instructions.text.trim().isEmpty
                    ? null
                    : m.instructions.text.trim(),
              ))
          .toList(growable: false);
      final labs = _labTests
          .where((l) => l.name.text.trim().isNotEmpty)
          .map((l) => TeleconsultLabTest(
                name: l.name.text.trim(),
                instructions: l.instructions.text.trim().isEmpty
                    ? null
                    : l.instructions.text.trim(),
              ))
          .toList(growable: false);

      await ref.read(caregiverTeleconsultApiProvider).submitClinicalRecord(
            tc.id,
            chiefComplaint: (_complaintCtrl.text.trim().isEmpty
                    ? tc.chiefComplaint
                    : _complaintCtrl.text.trim()),
            assessment: _assessmentCtrl.text.trim(),
            notes: _notesCtrl.text.trim(),
            medicines: meds,
            labTests: labs,
            followUpDays: int.tryParse(_followUpCtrl.text.trim()),
            escalatedInPerson: _escalatedInPerson,
            callQualityRating: _callQualityRating,
            outcome: _outcome,
            safetyFlag: _safetyFlag,
            safetyNote: _safetyNoteCtrl.text.trim().isEmpty
                ? null
                : _safetyNoteCtrl.text.trim(),
            confirmedAppropriate: _confirmedAppropriate,
          );
      if (!mounted) return;
      AppToast.show(context, 'Clinical record locked & consultation completed!');
      await _load(silent: true);
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _addAddendum(TeleconsultDetail tc) async {
    final text = _addendumCtrl.text.trim();
    if (text.isEmpty) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(caregiverTeleconsultApiProvider)
          .addAddendum(tc.id, content: text);
      _addendumCtrl.clear();
      if (!mounted) return;
      AppToast.show(context, 'Addendum saved.');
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
      await ref.read(caregiverTeleconsultApiProvider).sendMessage(tc.id, body);
      await _load(silent: true);
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    }
  }

  Future<void> _openPrescription(TeleconsultDetail tc) async {
    final url =
        ref.read(caregiverTeleconsultApiProvider).prescriptionUrl(tc.id);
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
              : _buildBody(_detail!, c),
    );
  }

  Widget _buildBody(TeleconsultDetail tc, dynamic c) {
    final canCall = tc.status == 'CONFIRMED' ||
        tc.status == 'IN_CALL' ||
        tc.status == 'AWAITING_NOTES';
    final canSubmitRecord = tc.clinicalRecord == null &&
        (tc.status == 'CONFIRMED' ||
            tc.status == 'IN_CALL' ||
            tc.status == 'AWAITING_NOTES');
    final isReadOnly = tc.status == 'COMPLETED' ||
        tc.status == 'CANCELLED' ||
        tc.status == 'DECLINED';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Patient summary & call controls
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
                      '${tc.mode} · ${tc.durationMinutes} min',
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
                tc.patientName,
                variant: TypeVariant.title,
                weight: AppFontWeight.extrabold,
              ),
              const SizedBox(height: 4),
              AppText(
                'Chief complaint: ${tc.chiefComplaint}',
                variant: TypeVariant.small,
                color: c.textMuted,
              ),
              if ((tc.patientMedicalContext ?? '').isNotEmpty) ...[
                const SizedBox(height: 4),
                AppText(
                  'Medical history: ${tc.patientMedicalContext}',
                  variant: TypeVariant.caption,
                  color: c.textMuted,
                ),
              ],
              const SizedBox(height: Space.md),
              if (tc.status == 'REQUESTED')
                Row(
                  children: [
                    Expanded(
                      child: AppButton(
                        label: 'Decline & Refund',
                        variant: ButtonVariant.ghost,
                        loading: _busy,
                        onPressed: _busy
                            ? null
                            : () async {
                                setState(() => _busy = true);
                                try {
                                  await ref
                                      .read(caregiverTeleconsultApiProvider)
                                      .decline(tc.id, reason: 'Unavailable');
                                  await _load(silent: true);
                                } finally {
                                  if (mounted) setState(() => _busy = false);
                                }
                              },
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: AppButton(
                        label: 'Accept Request',
                        loading: _busy,
                        onPressed: _busy
                            ? null
                            : () async {
                                setState(() => _busy = true);
                                try {
                                  await ref
                                      .read(caregiverTeleconsultApiProvider)
                                      .accept(tc.id);
                                  await _load(silent: true);
                                } finally {
                                  if (mounted) setState(() => _busy = false);
                                }
                              },
                      ),
                    ),
                  ],
                ),
              if (canCall) ...[
                AppButton(
                  label: tc.callLogsCount > 0
                      ? 'Rejoin Video Call'
                      : 'Start Video Call',
                  icon: LucideIcons.video,
                  block: true,
                  onPressed: () => _startVideoCall(tc),
                ),
                if (tc.status != 'AWAITING_NOTES') ...[
                  const SizedBox(height: Space.sm),
                  AppButton(
                    label: 'End Call & Write Notes',
                    icon: LucideIcons.phoneOff,
                    variant: ButtonVariant.secondary,
                    block: true,
                    loading: _busy,
                    onPressed: _busy ? null : () => _endCallSession(tc),
                  ),
                ],
              ],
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
            ],
          ),
        ),

        // Clinical Record form (when not yet submitted)
        if (canSubmitRecord) ...[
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
                  'Clinical Record & Prescription',
                  variant: TypeVariant.lead,
                  weight: AppFontWeight.bold,
                ),
                const SizedBox(height: Space.md),
                AppTextField(
                  label: 'Chief Complaint',
                  controller: _complaintCtrl,
                ),
                const SizedBox(height: Space.sm),
                AppTextField(
                  label: 'Assessment / Diagnosis *',
                  controller: _assessmentCtrl,
                ),
                const SizedBox(height: Space.sm),
                AppTextField(
                  label: 'Clinical Notes & Advice *',
                  controller: _notesCtrl,
                  maxLines: 3,
                ),
                const SizedBox(height: Space.md),
                Row(
                  children: [
                    const Expanded(
                      child: AppText('Medicines (Rx)',
                          variant: TypeVariant.small,
                          weight: AppFontWeight.bold),
                    ),
                    TextButton.icon(
                      onPressed: () =>
                          setState(() => _medicines.add(_MedDraft())),
                      icon: const Icon(LucideIcons.plus, size: 15),
                      label: const Text('Add'),
                    ),
                  ],
                ),
                ...List.generate(_medicines.length, (i) {
                  final m = _medicines[i];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: Space.sm),
                    child: Container(
                      padding: const EdgeInsets.all(Space.sm),
                      decoration: BoxDecoration(
                        color: c.surfaceMuted,
                        borderRadius: BorderRadius.circular(Radii.md),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: AppTextField(
                                  hint: 'Medicine name',
                                  controller: m.name,
                                ),
                              ),
                              IconButton(
                                icon: Icon(LucideIcons.trash2,
                                    size: 16,
                                    color: c.feedback('danger700')),
                                onPressed: () => setState(() {
                                  _medicines.removeAt(i).dispose();
                                }),
                              ),
                            ],
                          ),
                          const SizedBox(height: Space.xs),
                          Row(
                            children: [
                              Expanded(
                                child: AppTextField(
                                    hint: 'Dosage (500mg)',
                                    controller: m.dosage),
                              ),
                              const SizedBox(width: Space.xs),
                              Expanded(
                                child: AppTextField(
                                    hint: 'Freq (BD/TDS)',
                                    controller: m.frequency),
                              ),
                              const SizedBox(width: Space.xs),
                              SizedBox(
                                width: 64,
                                child: AppTextField(
                                  hint: 'Days',
                                  controller: m.days,
                                  keyboardType: TextInputType.number,
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),
                Row(
                  children: [
                    const Expanded(
                      child: AppText('Lab Tests',
                          variant: TypeVariant.small,
                          weight: AppFontWeight.bold),
                    ),
                    TextButton.icon(
                      onPressed: () =>
                          setState(() => _labTests.add(_LabDraft())),
                      icon: const Icon(LucideIcons.plus, size: 15),
                      label: const Text('Add'),
                    ),
                  ],
                ),
                ...List.generate(_labTests.length, (i) {
                  final l = _labTests[i];
                  return Padding(
                    padding: const EdgeInsets.only(bottom: Space.xs),
                    child: Row(
                      children: [
                        Expanded(
                          child: AppTextField(
                              hint: 'Lab test name (e.g. CBC)',
                              controller: l.name),
                        ),
                        IconButton(
                          icon: Icon(LucideIcons.trash2,
                              size: 16, color: c.feedback('danger700')),
                          onPressed: () => setState(() {
                            _labTests.removeAt(i).dispose();
                          }),
                        ),
                      ],
                    ),
                  );
                }),
                const SizedBox(height: Space.sm),
                AppTextField(
                  label: 'Follow-up in days (optional)',
                  controller: _followUpCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const AppText(
                    'Advised in-person / ER evaluation',
                    variant: TypeVariant.small,
                  ),
                  value: _escalatedInPerson,
                  onChanged: (v) => setState(() => _escalatedInPerson = v),
                ),
                const SizedBox(height: Space.xs),
                DropdownButtonFormField<String>(
                  initialValue: _outcome,
                  decoration: const InputDecoration(
                    labelText: 'Consultation Outcome',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: const [
                    DropdownMenuItem(
                      value: 'COMPLETED_NORMALLY',
                      child: Text('Completed normally'),
                    ),
                    DropdownMenuItem(
                      value: 'ESCALATED_IN_PERSON',
                      child: Text('Escalated to in-person / ER'),
                    ),
                    DropdownMenuItem(
                      value: 'TECHNICAL_ISSUE',
                      child: Text('Technical issue'),
                    ),
                    DropdownMenuItem(
                      value: 'PATIENT_NO_SHOW',
                      child: Text('Patient no-show'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _outcome = v);
                  },
                ),
                const SizedBox(height: Space.sm),
                Row(
                  children: [
                    const Expanded(
                      child: AppText('Call quality rating',
                          variant: TypeVariant.small),
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: List.generate(5, (i) {
                        final star = i + 1;
                        return GestureDetector(
                          onTap: () =>
                              setState(() => _callQualityRating = star),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: Icon(
                              LucideIcons.star,
                              size: 20,
                              color: star <= _callQualityRating
                                  ? const Color(0xFFF59E0B)
                                  : const Color(0xFFD1D5DB),
                            ),
                          ),
                        );
                      }),
                    ),
                  ],
                ),
                SwitchListTile.adaptive(
                  contentPadding: EdgeInsets.zero,
                  title: const AppText(
                    'Flag safety / clinical concern for admin review',
                    variant: TypeVariant.small,
                  ),
                  value: _safetyFlag,
                  onChanged: (v) => setState(() => _safetyFlag = v),
                ),
                if (_safetyFlag) ...[
                  AppTextField(
                    label: 'Safety note',
                    controller: _safetyNoteCtrl,
                    maxLines: 2,
                  ),
                  const SizedBox(height: Space.sm),
                ],
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _confirmedAppropriate,
                  onChanged: (v) =>
                      setState(() => _confirmedAppropriate = v ?? false),
                  title: const AppText(
                    'I confirm this teleconsultation and clinical record are complete and clinically appropriate.',
                    variant: TypeVariant.caption,
                  ),
                ),
                const SizedBox(height: Space.md),
                AppButton(
                  label: 'Lock Record & Complete',
                  icon: LucideIcons.shieldCheck,
                  block: true,
                  loading: _busy,
                  onPressed: _busy ? null : () => _submitClinicalRecord(tc),
                ),
              ],
            ),
          ),
        ],

        // Locked record + addendum
        if (tc.clinicalRecord != null) ...[
          const SizedBox(height: Space.lg),
          Container(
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
                      'Clinical Record Locked',
                      variant: TypeVariant.lead,
                      weight: AppFontWeight.bold,
                    ),
                  ],
                ),
                const SizedBox(height: Space.sm),
                AppText('Assessment: ${tc.clinicalRecord!.assessment}',
                    variant: TypeVariant.small),
                const SizedBox(height: 4),
                AppText(tc.clinicalRecord!.notes,
                    variant: TypeVariant.small, color: c.textMuted),
                const SizedBox(height: Space.md),
                AppTextField(
                  label: 'Append Timestamped Addendum',
                  hint: 'Additional advice or follow-up note...',
                  controller: _addendumCtrl,
                  maxLines: 2,
                ),
                const SizedBox(height: Space.sm),
                AppButton(
                  label: 'Save Addendum',
                  variant: ButtonVariant.secondary,
                  block: true,
                  loading: _busy,
                  onPressed: _busy ? null : () => _addAddendum(tc),
                ),
              ],
            ),
          ),
        ],

        // Chat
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
                AppText('No messages yet.',
                    variant: TypeVariant.small, color: c.textMuted)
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
                        hint: 'Send a message to patient...',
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

class _MedDraft {
  final name = TextEditingController();
  final dosage = TextEditingController();
  final frequency = TextEditingController();
  final days = TextEditingController();
  final instructions = TextEditingController();
  void dispose() {
    name.dispose();
    dosage.dispose();
    frequency.dispose();
    days.dispose();
    instructions.dispose();
  }
}

class _LabDraft {
  final name = TextEditingController();
  final instructions = TextEditingController();
  void dispose() {
    name.dispose();
    instructions.dispose();
  }
}
