import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/toast.dart';
import '../data/caregiver_providers.dart';
import '../domain/enums.dart';
import '../domain/medical_order.dart';
import 'cg_profile_screen.dart';

/// Doctor's bottom-sheet drawer to write a prescription and order lab tests.
class AddPrescriptionSheet extends ConsumerStatefulWidget {
  const AddPrescriptionSheet({
    super.key,
    required this.visitId,
    this.onCreated,
  });

  final String visitId;
  final VoidCallback? onCreated;

  static Future<void> show({
    required BuildContext context,
    required String visitId,
    VoidCallback? onCreated,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => AddPrescriptionSheet(
        visitId: visitId,
        onCreated: onCreated,
      ),
    );
  }

  @override
  ConsumerState<AddPrescriptionSheet> createState() => _AddPrescriptionSheetState();
}

class _MedItem {
  _MedItem({
    String name = '',
    String dosage = '',
    String frequency = '',
    String duration = '',
    String instructions = '',
  })  : nameCtrl = TextEditingController(text: name),
        dosageCtrl = TextEditingController(text: dosage),
        freqCtrl = TextEditingController(text: frequency),
        durCtrl = TextEditingController(text: duration),
        notesCtrl = TextEditingController(text: instructions);

  final TextEditingController nameCtrl;
  final TextEditingController dosageCtrl;
  final TextEditingController freqCtrl;
  final TextEditingController durCtrl;
  final TextEditingController notesCtrl;

  void dispose() {
    nameCtrl.dispose();
    dosageCtrl.dispose();
    freqCtrl.dispose();
    durCtrl.dispose();
    notesCtrl.dispose();
  }
}

class _LabItem {
  _LabItem({String name = '', String instructions = ''})
      : nameCtrl = TextEditingController(text: name),
        notesCtrl = TextEditingController(text: instructions);

  final TextEditingController nameCtrl;
  final TextEditingController notesCtrl;

  void dispose() {
    nameCtrl.dispose();
    notesCtrl.dispose();
  }
}

class _AddPrescriptionSheetState extends ConsumerState<AddPrescriptionSheet> {
  final _diagnosisCtrl = TextEditingController();
  final List<_MedItem> _meds = [];
  final List<_LabItem> _labs = [];
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    // Start with 1 medicine and 1 lab test row ready
    _meds.add(_MedItem(
      name: 'Panadol (Paracetamol 500mg)',
      dosage: '1 tablet',
      frequency: 'SOS for fever / pain',
      duration: '3 days',
      instructions: 'Take after meals',
    ));
    _labs.add(_LabItem(
      name: 'Complete Blood Count (CBC)',
      instructions: 'Standard venous sample',
    ));
  }

  @override
  void dispose() {
    _diagnosisCtrl.dispose();
    for (final m in _meds) {
      m.dispose();
    }
    for (final l in _labs) {
      l.dispose();
    }
    super.dispose();
  }

  void _addMed({String name = '', String dosage = '', String freq = '', String dur = ''}) {
    setState(() {
      _meds.add(_MedItem(name: name, dosage: dosage, frequency: freq, duration: dur));
    });
  }

  void _addLab({String name = '', String notes = ''}) {
    setState(() {
      _labs.add(_LabItem(name: name, instructions: notes));
    });
  }

  Future<void> _submit() async {
    final profile = ref.read(caregiverProfileProvider).asData?.value;
    if (profile != null && profile.profile.specialty != Specialty.doctor) {
      AppToast.show(
        context,
        'Only verified Doctors can issue prescriptions and medical orders',
        error: true,
      );
      return;
    }

    final diagnosis = _diagnosisCtrl.text.trim();
    final medicines = <Medicine>[];
    for (final m in _meds) {
      final name = m.nameCtrl.text.trim();
      if (name.isNotEmpty) {
        medicines.add(Medicine(
          name: name,
          dosage: m.dosageCtrl.text.trim().isEmpty ? null : m.dosageCtrl.text.trim(),
          frequency: m.freqCtrl.text.trim().isEmpty ? null : m.freqCtrl.text.trim(),
          duration: m.durCtrl.text.trim().isEmpty ? null : m.durCtrl.text.trim(),
          instructions: m.notesCtrl.text.trim().isEmpty ? null : m.notesCtrl.text.trim(),
        ));
      }
    }

    final labTests = <LabTest>[];
    for (final l in _labs) {
      final name = l.nameCtrl.text.trim();
      if (name.isNotEmpty) {
        labTests.add(LabTest(
          name: name,
          instructions: l.notesCtrl.text.trim().isEmpty ? null : l.notesCtrl.text.trim(),
        ));
      }
    }

    if (diagnosis.isEmpty && medicines.isEmpty && labTests.isEmpty) {
      AppToast.show(context, 'Please add a diagnosis, medicine, or lab test');
      return;
    }

    setState(() => _submitting = true);
    try {
      final dto = CreateMedicalOrderInput(
        diagnosis: diagnosis.isEmpty ? 'Clinical Assessment' : diagnosis,
        medicines: medicines.isEmpty ? null : medicines,
        labTests: labTests.isEmpty ? null : labTests,
      );

      await ref.read(caregiverApiProvider).createMedicalOrder(widget.visitId, dto);

      if (mounted) {
        AppToast.show(context, 'Prescription and lab order issued successfully');
        widget.onCreated?.call();
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (mounted) {
        AppToast.show(context, 'Failed to save order: $e');
      }
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.90,
      ),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Drag handle
          Padding(
            padding: const EdgeInsets.only(top: Space.sm, bottom: Space.xs),
            child: Container(
              width: 44,
              height: 4,
              decoration: BoxDecoration(
                color: c.borderStrong,
                borderRadius: BorderRadius.circular(Radii.pill),
              ),
            ),
          ),
          // Header
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.md, Space.sm),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: c.brand(50),
                    borderRadius: BorderRadius.circular(Radii.md),
                  ),
                  child: Icon(LucideIcons.stethoscope,
                      color: c.brand(700), size: 20),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(
                        'Issue Prescription & Labs',
                        variant: TypeVariant.title,
                        weight: AppFontWeight.bold,
                      ),
                      AppText(
                        'Doctor Consultation Clinical Order',
                        variant: TypeVariant.caption,
                        color: c.textMuted,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(LucideIcons.x, color: c.textMuted, size: 20),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          // Scrollable body
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                Space.lg,
                Space.lg,
                Space.lg,
                Space.lg + MediaQuery.viewInsetsOf(context).bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Diagnosis
                  AppText('DIAGNOSIS / CLINICAL IMPRESSION',
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.extrabold,
                      color: c.brand(700)),
                  const SizedBox(height: Space.xs),
                  AppTextField(
                    controller: _diagnosisCtrl,
                    hint: 'e.g. Acute bronchitis, Type 2 diabetes...',
                    prefix: Icon(LucideIcons.clipboardSignature,
                        size: 18, color: c.textMuted),
                  ),
                  const SizedBox(height: Space.xl),

                  // Medicines Section
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      AppText(
                        'PRESCRIBED MEDICINES (${_meds.length})',
                        variant: TypeVariant.caption,
                        weight: AppFontWeight.extrabold,
                        color: const Color(0xFF2563EB),
                      ),
                      TextButton.icon(
                        onPressed: () => _addMed(),
                        icon: const Icon(LucideIcons.plus, size: 16),
                        label: const AppText(
                          'Add Medicine',
                          variant: TypeVariant.small,
                          weight: AppFontWeight.bold,
                          color: Color(0xFF2563EB),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.xs),
                  // Quick med presets
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _QuickChip(
                        label: '+ Augmentin 625mg',
                        onTap: () => _addMed(
                            name: 'Augmentin 625mg',
                            dosage: '1 tab',
                            freq: 'Twice daily',
                            dur: '5 days'),
                      ),
                      _QuickChip(
                        label: '+ Panadol 500mg',
                        onTap: () => _addMed(
                            name: 'Panadol 500mg',
                            dosage: '1-2 tabs',
                            freq: 'TDS (8-hourly)',
                            dur: '3 days'),
                      ),
                      _QuickChip(
                        label: '+ Omeprazole 20mg',
                        onTap: () => _addMed(
                            name: 'Omeprazole 20mg',
                            dosage: '1 cap',
                            freq: 'Before breakfast',
                            dur: '14 days'),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.sm),
                  for (var i = 0; i < _meds.length; i++) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: Space.md),
                      child: PremiumCard(
                        padding: const EdgeInsets.all(Space.md),
                        child: Column(
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: AppTextField(
                                    controller: _meds[i].nameCtrl,
                                    hint: 'Medicine name & strength',
                                    prefix: const Icon(LucideIcons.pill,
                                        size: 16, color: Color(0xFF2563EB)),
                                  ),
                                ),
                                if (_meds.length > 1) ...[
                                  const SizedBox(width: Space.xs),
                                  IconButton(
                                    icon: Icon(LucideIcons.trash2,
                                        size: 18, color: c.dangerSoft),
                                    onPressed: () =>
                                        setState(() => _meds.removeAt(i)),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: Space.sm),
                            Row(
                              children: [
                                Expanded(
                                  child: AppTextField(
                                    controller: _meds[i].dosageCtrl,
                                    hint: 'Dosage (e.g. 1 tab)',
                                  ),
                                ),
                                const SizedBox(width: Space.sm),
                                Expanded(
                                  child: AppTextField(
                                    controller: _meds[i].freqCtrl,
                                    hint: 'Freq (e.g. BD / 1-0-1)',
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: Space.sm),
                            Row(
                              children: [
                                Expanded(
                                  child: AppTextField(
                                    controller: _meds[i].durCtrl,
                                    hint: 'Duration (e.g. 5 days)',
                                  ),
                                ),
                                const SizedBox(width: Space.sm),
                                Expanded(
                                  child: AppTextField(
                                    controller: _meds[i].notesCtrl,
                                    hint: 'Instructions (optional)',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],

                  const SizedBox(height: Space.lg),

                  // Lab Tests Section
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      AppText(
                        'LAB TESTS & INVESTIGATIONS (${_labs.length})',
                        variant: TypeVariant.caption,
                        weight: AppFontWeight.extrabold,
                        color: const Color(0xFF059669),
                      ),
                      TextButton.icon(
                        onPressed: () => _addLab(),
                        icon: const Icon(LucideIcons.plus, size: 16),
                        label: const AppText(
                          'Add Lab Test',
                          variant: TypeVariant.small,
                          weight: AppFontWeight.bold,
                          color: Color(0xFF059669),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.xs),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _QuickChip(
                        label: '+ CBC (Blood CP)',
                        onTap: () => _addLab(
                            name: 'Complete Blood Count (CBC)',
                            notes: 'Routine venous blood'),
                      ),
                      _QuickChip(
                        label: '+ HbA1c',
                        onTap: () => _addLab(
                            name: 'HbA1c Glycated Hemoglobin',
                            notes: 'No fasting required'),
                      ),
                      _QuickChip(
                        label: '+ Fasting Blood Sugar',
                        onTap: () => _addLab(
                            name: 'Fasting Blood Sugar (FBS)',
                            notes: '8-10 hours fasting'),
                      ),
                      _QuickChip(
                        label: '+ Lipid Profile',
                        onTap: () => _addLab(
                            name: 'Serum Lipid Profile',
                            notes: '12 hours fasting'),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.sm),
                  for (var i = 0; i < _labs.length; i++) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: Space.md),
                      child: PremiumCard(
                        padding: const EdgeInsets.all(Space.md),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                children: [
                                  AppTextField(
                                    controller: _labs[i].nameCtrl,
                                    hint: 'Test name (e.g. Chest X-Ray, CBC)',
                                    prefix: const Icon(LucideIcons.flaskConical,
                                        size: 16, color: Color(0xFF059669)),
                                  ),
                                  const SizedBox(height: Space.sm),
                                  AppTextField(
                                    controller: _labs[i].notesCtrl,
                                    hint: 'Instructions (e.g. 12h fasting)',
                                  ),
                                ],
                              ),
                            ),
                            if (_labs.length > 1) ...[
                              const SizedBox(width: Space.xs),
                              IconButton(
                                icon: Icon(LucideIcons.trash2,
                                    size: 18, color: c.dangerSoft),
                                onPressed: () =>
                                    setState(() => _labs.removeAt(i)),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          // CTA Row
          Container(
            padding: EdgeInsets.fromLTRB(
              Space.lg,
              Space.md,
              Space.lg,
              Space.lg + MediaQuery.paddingOf(context).bottom,
            ),
            decoration: BoxDecoration(
              color: c.surface,
              border: Border(top: BorderSide(color: c.border)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: AppButton(
                    label: _submitting
                        ? 'Issuing Prescription...'
                        : 'Issue Prescription & Orders',
                    icon: LucideIcons.send,
                    loading: _submitting,
                    onPressed: _submit,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  const _QuickChip({required this.label, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(Radii.pill),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: c.surfaceMuted,
          borderRadius: BorderRadius.circular(Radii.pill),
          border: Border.all(color: c.border),
        ),
        child: AppText(
          label,
          variant: TypeVariant.caption,
          weight: AppFontWeight.semibold,
          color: c.text,
        ),
      ),
    );
  }
}
