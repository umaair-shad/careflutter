import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_autocomplete_field.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/segmented.dart';
import '../../../shared/widgets/tinted_icon.dart';
import '../../../shared/widgets/toast.dart';
import '../data/caregiver_providers.dart';
import '../domain/enums.dart';
import '../domain/medical_order.dart';
import 'cg_profile_screen.dart';

// The same clinical autocomplete hints the web form offers through <datalist>.
// They are suggestions only — a row is never pre-filled from these lists.
const _medNames = [
  'Augmentin 625mg', 'Panadol 500mg', 'Brufen 400mg', 'Flagyl 400mg',
  'Risek 20mg (Omeprazole)', 'Ciprofloxacin 500mg',
  'Azomax 500mg (Azithromycin)', 'Paracetamol Syrup', 'Arinac Forte',
  'Gravinate 50mg', 'Ponstan 500mg', 'Sancos Syrup',
];
const _medDosages = [
  '1 tablet', '2 tablets', '500 mg', '250 mg', '100 mg', '5 ml (1 tsp)',
  '10 ml (2 tsp)', '1 sachet', '1 puff', '2 drops', '1 capsule',
];
const _medFrequencies = [
  '1-0-1 (Twice daily)', '1-1-1 (Thrice daily)', '1-0-0 (Morning only)',
  '0-0-1 (Night / Bedtime)', 'Once daily (OD)', 'Twice daily (BD)',
  'Three times daily (TDS)', 'Four times daily (QDS)', 'Every 8 hours',
  'Every 12 hours', 'As needed (SOS / PRN)',
];

const _quickFrequencies = [
  ('1-0-1 (Twice daily)', '1-0-1'),
  ('1-1-1 (Thrice daily)', '1-1-1'),
  ('1-0-0 (Morning)', '1-0-0'),
  ('0-0-1 (Night)', '0-0-1'),
  ('As needed (SOS)', 'SOS'),
];

const _quickDurations = ['3 days', '5 days', '7 days', '10 days', '14 days'];
const _medDurations = [
  '3 days', '5 days', '7 days', '10 days', '14 days', '1 month',
  'Ongoing / As directed',
];
const _medInstructions = [
  'Take after meals', 'Take before meals', 'Take with food',
  'Take on an empty stomach', 'Take at bedtime', 'Take with plenty of water',
  'Dissolve in water before drinking',
];
const _labNames = [
  'Complete Blood Count (CBC)', 'Serum Creatinine',
  'Blood Sugar Fasting (BSF)', 'Blood Sugar Random (BSR)', 'HbA1c',
  'Liver Function Tests (LFT)', 'Lipid Profile',
  'Urine Routine Examination (Urine R/E)', 'Serum Electrolytes',
  'Thyroid Profile (TSH, Free T3, Free T4)', 'Chest X-Ray (PA View)',
  '12-Lead ECG', 'Ultrasound Abdomen & Pelvis',
];
const _labInstructions = [
  '10-12 hours fasting required', 'Morning first midstream urine sample',
  'No special preparation required',
  'Drink plenty of water before scan (full bladder)',
];

/// Doctor's bottom-sheet drawer to write a prescription and order lab tests.
/// Rows start empty and use the same templates/fields as the web visit form.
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
      // Prescriptions are clinical English documents — never mirror their
      // layout or medicine/dosage text in the Urdu UI.
      builder: (_) => Directionality(
        textDirection: TextDirection.ltr,
        child: AddPrescriptionSheet(
          visitId: visitId,
          onCreated: onCreated,
        ),
      ),
    );
  }

  @override
  ConsumerState<AddPrescriptionSheet> createState() => _AddPrescriptionSheetState();
}

class _MedItem {
  _MedItem()
      : nameCtrl = TextEditingController(),
        dosageCtrl = TextEditingController(),
        freqCtrl = TextEditingController(),
        durCtrl = TextEditingController(),
        notesCtrl = TextEditingController();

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
  _LabItem()
      : nameCtrl = TextEditingController(),
        notesCtrl = TextEditingController();

  final TextEditingController nameCtrl;
  final TextEditingController notesCtrl;

  void dispose() {
    nameCtrl.dispose();
    notesCtrl.dispose();
  }
}

class _AddPrescriptionSheetState extends ConsumerState<AddPrescriptionSheet> {
  final _diagnosisCtrl = TextEditingController();
  final List<_MedItem> _meds = [_MedItem()];
  final List<_LabItem> _labs = [];
  int _section = 0; // 0 = Medicines, 1 = Lab tests
  bool _submitting = false;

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

  void _addMed() => setState(() => _meds.add(_MedItem()));

  void _addLab() => setState(() => _labs.add(_LabItem()));

  void _removeMed(int index) => setState(() {
        _meds.removeAt(index).dispose();
      });

  void _removeLab(int index) => setState(() {
        _labs.removeAt(index).dispose();
      });

  Future<void> _submit() async {
    final profile = ref.read(caregiverProfileProvider).asData?.value;
    if (profile != null && profile.profile.specialty != Specialty.doctor) {
      AppToast.show(
        context,
        'Only verified Doctors can issue prescriptions',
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
          dosage: _nullable(m.dosageCtrl.text),
          frequency: _nullable(m.freqCtrl.text),
          duration: _nullable(m.durCtrl.text),
          instructions: _nullable(m.notesCtrl.text),
        ));
      }
    }

    final labTests = <LabTest>[];
    for (final l in _labs) {
      final name = l.nameCtrl.text.trim();
      if (name.isNotEmpty) {
        labTests.add(LabTest(
          name: name,
          instructions: _nullable(l.notesCtrl.text),
        ));
      }
    }

    if (diagnosis.isEmpty && medicines.isEmpty && labTests.isEmpty) {
      AppToast.show(context, 'Please add a diagnosis, medicine, or test');
      return;
    }

    setState(() => _submitting = true);
    try {
      final dto = CreateMedicalOrderInput(
        diagnosis: diagnosis.isEmpty ? null : diagnosis,
        medicines: medicines.isEmpty ? null : medicines,
        labTests: labTests.isEmpty ? null : labTests,
      );

      await ref.read(caregiverApiProvider).createMedicalOrder(widget.visitId, dto);

      if (mounted) {
        AppToast.show(context, 'Prescription issued successfully');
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

  static String? _nullable(String value) {
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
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
                        'Add Prescription',
                        variant: TypeVariant.title,
                        weight: AppFontWeight.bold,
                      ),
                      AppText(
                        'Clinical Rx & Lab tests',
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
                  Row(
                    children: [
                      const TintedIcon(
                        icon: LucideIcons.notebookPen,
                        tone: IconTone.blue,
                        size: 28,
                      ),
                      const SizedBox(width: Space.xs + 2),
                      AppText('DIAGNOSIS',
                          variant: TypeVariant.caption,
                          weight: AppFontWeight.extrabold,
                          color: c.brand(700)),
                    ],
                  ),
                  const SizedBox(height: Space.xs),
                  AppTextField(
                    controller: _diagnosisCtrl,
                    hint: 'e.g. Flu, Infection, Hypertension...',
                    maxLines: 3,
                    minLines: 2,
                    textInputAction: TextInputAction.newline,
                    keyboardType: TextInputType.multiline,
                    inputFormatters: [
                      LengthLimitingTextInputFormatter(1000),
                    ],
                  ),
                  const SizedBox(height: Space.lg),
                  Segmented<int>(
                    value: _section,
                    options: [
                      SegmentOption(0, 'Medicines (${_meds.length})'),
                      SegmentOption(1, 'Lab Tests (${_labs.length})'),
                    ],
                    onChanged: (next) => setState(() {
                      _section = next;
                      if (next == 1 && _labs.isEmpty) {
                        _labs.add(_LabItem());
                      } else if (next == 0 && _meds.isEmpty) {
                        _meds.add(_MedItem());
                      }
                    }),
                  ),
                  const SizedBox(height: Space.md),

                  if (_section == 0) ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const TintedIcon(
                            icon: LucideIcons.pill,
                            tone: IconTone.teal,
                            size: 28,
                          ),
                          const SizedBox(width: Space.xs + 2),
                          AppText(
                            'MEDICINES (${_meds.length})',
                            variant: TypeVariant.caption,
                            weight: AppFontWeight.extrabold,
                            color: c.brand(700),
                          ),
                        ],
                      ),
                      TextButton.icon(
                        onPressed: _addMed,
                        icon: const Icon(LucideIcons.plus, size: 16),
                        label: const AppText(
                          'Add',
                          variant: TypeVariant.small,
                          weight: AppFontWeight.bold,
                          color: Color(0xFF0D9488),
                        ),
                      ),
                    ],
                  ),
                  if (_meds.isEmpty)
                    AppText('No medicines added yet.',
                        variant: TypeVariant.small, color: c.textMuted),
                  for (var i = 0; i < _meds.length; i++) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: Space.md),
                      child: PremiumCard(
                        padding: const EdgeInsets.all(Space.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: c.brand(50),
                                    borderRadius:
                                        BorderRadius.circular(Radii.pill),
                                  ),
                                  child: AppText('Medicine ${i + 1}',
                                      variant: TypeVariant.caption,
                                      weight: AppFontWeight.bold,
                                      color: c.brand(700)),
                                ),
                                const Spacer(),
                                InkWell(
                                  onTap: () => _removeMed(i),
                                  borderRadius:
                                      BorderRadius.circular(Radii.pill),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: c.dangerSoft,
                                      borderRadius:
                                          BorderRadius.circular(Radii.pill),
                                      border: Border.all(
                                          color: c.feedback('danger200')),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(LucideIcons.trash2,
                                            size: 13, color: c.danger),
                                        const SizedBox(width: 4),
                                        AppText(
                                          'Remove',
                                          variant: TypeVariant.caption,
                                          weight: AppFontWeight.bold,
                                          color: c.danger,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: Space.sm),
                            AppAutocompleteField(
                              label: 'Medicine',
                              hint: 'e.g. Panadol 500mg',
                              controller: _meds[i].nameCtrl,
                              suggestions: _medNames,
                              prefix: Icon(LucideIcons.pill,
                                  size: 16, color: c.brand(700)),
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(200),
                              ],
                            ),
                            const SizedBox(height: Space.sm),
                            Row(
                              children: [
                                Expanded(
                                  child: AppAutocompleteField(
                                    label: 'Dosage',
                                    hint: 'e.g. 1 tablet',
                                    controller: _meds[i].dosageCtrl,
                                    suggestions: _medDosages,
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(100),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: Space.sm),
                                Expanded(
                                  child: AppAutocompleteField(
                                    label: 'Frequency',
                                    hint: 'e.g. 1-0-1',
                                    controller: _meds[i].freqCtrl,
                                    suggestions: _medFrequencies,
                                    inputFormatters: [
                                      LengthLimitingTextInputFormatter(100),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  Text('Frequency: ',
                                      style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: c.textSubtle)),
                                  for (final (fullText, shortLabel)
                                      in _quickFrequencies) ...[
                                    InkWell(
                                      onTap: () {
                                        setState(() {
                                          _meds[i].freqCtrl.text = fullText;
                                        });
                                      },
                                      borderRadius:
                                          BorderRadius.circular(Radii.pill),
                                      child: Container(
                                        margin:
                                            const EdgeInsets.only(right: 6),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: _meds[i].freqCtrl.text ==
                                                  fullText
                                              ? c.brand(50)
                                              : c.surfaceMuted,
                                          borderRadius: BorderRadius.circular(
                                              Radii.pill),
                                          border: Border.all(
                                            color: _meds[i].freqCtrl.text ==
                                                    fullText
                                                ? c.brand(300)
                                                : c.border,
                                          ),
                                        ),
                                        child: Text(
                                          shortLabel,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: _meds[i].freqCtrl.text ==
                                                    fullText
                                                ? c.brand(700)
                                                : c.textMuted,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: Space.sm),
                            AppAutocompleteField(
                              label: 'Duration',
                              hint: 'e.g. 5 days',
                              controller: _meds[i].durCtrl,
                              suggestions: _medDurations,
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(50),
                              ],
                            ),
                            const SizedBox(height: 6),
                            SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: [
                                  Text('Duration: ',
                                      style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          color: c.textSubtle)),
                                  for (final d in _quickDurations) ...[
                                    InkWell(
                                      onTap: () {
                                        setState(() {
                                          _meds[i].durCtrl.text = d;
                                        });
                                      },
                                      borderRadius:
                                          BorderRadius.circular(Radii.pill),
                                      child: Container(
                                        margin:
                                            const EdgeInsets.only(right: 6),
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: _meds[i].durCtrl.text == d
                                              ? c.brand(50)
                                              : c.surfaceMuted,
                                          borderRadius: BorderRadius.circular(
                                              Radii.pill),
                                          border: Border.all(
                                            color: _meds[i].durCtrl.text == d
                                                ? c.brand(300)
                                                : c.border,
                                          ),
                                        ),
                                        child: Text(
                                          d,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: _meds[i].durCtrl.text == d
                                                ? c.brand(700)
                                                : c.textMuted,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            const SizedBox(height: Space.sm),
                            AppAutocompleteField(
                              label: 'Instructions',
                              hint: 'e.g. Take after meals with warm water, avoid dairy...',
                              controller: _meds[i].notesCtrl,
                              suggestions: _medInstructions,
                              minLines: 2,
                              maxLines: 3,
                              keyboardType: TextInputType.multiline,
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(500),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],

                  ] else ...[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const TintedIcon(
                            icon: LucideIcons.flaskConical,
                            tone: IconTone.violet,
                            size: 28,
                          ),
                          const SizedBox(width: Space.xs + 2),
                          AppText(
                            'LAB TESTS (${_labs.length})',
                            variant: TypeVariant.caption,
                            weight: AppFontWeight.extrabold,
                            color: c.brand(700),
                          ),
                        ],
                      ),
                      TextButton.icon(
                        onPressed: _addLab,
                        icon: const Icon(LucideIcons.plus, size: 16),
                        label: AppText(
                          'Add',
                          variant: TypeVariant.small,
                          weight: AppFontWeight.bold,
                          color: c.brand(700),
                        ),
                      ),
                    ],
                  ),
                  if (_labs.isEmpty)
                    AppText('No lab tests added yet.',
                        variant: TypeVariant.small, color: c.textMuted),
                  for (var i = 0; i < _labs.length; i++) ...[
                    Padding(
                       padding: const EdgeInsets.only(bottom: Space.md),
                      child: PremiumCard(
                        padding: const EdgeInsets.all(Space.md),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: c.brand(50),
                                    borderRadius:
                                        BorderRadius.circular(Radii.pill),
                                  ),
                                  child: AppText('Test ${i + 1}',
                                      variant: TypeVariant.caption,
                                      weight: AppFontWeight.bold,
                                      color: c.brand(700)),
                                ),
                                const Spacer(),
                                InkWell(
                                  onTap: () => _removeLab(i),
                                  borderRadius:
                                      BorderRadius.circular(Radii.pill),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: c.dangerSoft,
                                      borderRadius:
                                          BorderRadius.circular(Radii.pill),
                                      border: Border.all(
                                          color: c.feedback('danger200')),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(LucideIcons.trash2,
                                            size: 13, color: c.danger),
                                        const SizedBox(width: 4),
                                        AppText(
                                          'Remove',
                                          variant: TypeVariant.caption,
                                          weight: AppFontWeight.bold,
                                          color: c.danger,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: Space.sm),
                            AppAutocompleteField(
                              label: 'Test name',
                              hint: 'e.g. CBC, Blood Sugar, LFT',
                              controller: _labs[i].nameCtrl,
                              suggestions: _labNames,
                              prefix: Icon(LucideIcons.flaskConical,
                                  size: 16, color: c.brand(700)),
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(200),
                              ],
                            ),
                            const SizedBox(height: Space.sm),
                            AppAutocompleteField(
                              label: 'Instructions (optional)',
                              hint: 'e.g. 10h fasting required, avoid fatty foods before test...',
                              controller: _labs[i].notesCtrl,
                              suggestions: _labInstructions,
                              minLines: 2,
                              maxLines: 3,
                              keyboardType: TextInputType.multiline,
                              inputFormatters: [
                                LengthLimitingTextInputFormatter(500),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  ],
                ],
              ),
            ),
          ),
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
                    label: _submitting ? 'Saving...' : 'Save Rx',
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
