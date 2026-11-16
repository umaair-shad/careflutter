import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';
import 'app_button.dart';
import 'app_sheet.dart';
import 'app_text.dart';
import 'prescription_pdf_builder.dart';

/// Interactive modal sheet displaying an authentic digital medical prescription.
///
/// Supports zooming and panning via [InteractiveViewer] and client-side
/// PDF downloading and opening via [PrescriptionPdfBuilder].
class PrescriptionViewerSheet extends StatefulWidget {
  const PrescriptionViewerSheet({
    super.key,
    required this.orderId,
    required this.doctorName,
    this.doctorLicense = 'PMDC-61204-P',
    this.doctorQualifications =
        'MBBS, FCPS (Internal Medicine), Consultant Physician',
    required this.patientName,
    this.patientAgeGender = '65 Yrs / Male',
    required this.visitDate,
    this.diagnosis,
    required this.medicines,
    required this.labTests,
  });

  final String orderId;
  final String doctorName;
  final String doctorLicense;
  final String doctorQualifications;
  final String patientName;
  final String patientAgeGender;
  final String visitDate;
  final String? diagnosis;
  final List<PrescriptionMedicineItem> medicines;
  final List<PrescriptionLabItem> labTests;

  /// Convenience presentation method using [showAppSheet].
  static Future<void> show({
    required BuildContext context,
    required String orderId,
    required String doctorName,
    String doctorLicense = 'PMDC-61204-P',
    String doctorQualifications =
        'MBBS, FCPS (Internal Medicine), Consultant Physician',
    required String patientName,
    String patientAgeGender = '65 Yrs / Male',
    required String visitDate,
    String? diagnosis,
    required List<PrescriptionMedicineItem> medicines,
    required List<PrescriptionLabItem> labTests,
  }) {
    return showAppSheet<void>(
      context: context,
      title: 'Digital Prescription',
      subtitle: 'Order #$orderId · $visitDate',
      body: (ctx) => PrescriptionViewerSheet(
        orderId: orderId,
        doctorName: doctorName,
        doctorLicense: doctorLicense,
        doctorQualifications: doctorQualifications,
        patientName: patientName,
        patientAgeGender: patientAgeGender,
        visitDate: visitDate,
        diagnosis: diagnosis,
        medicines: medicines,
        labTests: labTests,
      ),
    );
  }

  @override
  State<PrescriptionViewerSheet> createState() =>
      _PrescriptionViewerSheetState();
}

class _PrescriptionViewerSheetState extends State<PrescriptionViewerSheet> {
  bool _downloading = false;

  Future<void> _downloadPdf() async {
    if (_downloading) return;
    setState(() => _downloading = true);
    try {
      await PrescriptionPdfBuilder.saveAndOpenPdf(
        context: context,
        orderId: widget.orderId,
        doctorName: widget.doctorName,
        doctorLicense: widget.doctorLicense,
        doctorQualifications: widget.doctorQualifications,
        patientName: widget.patientName,
        patientAgeGender: widget.patientAgeGender,
        visitDate: widget.visitDate,
        diagnosis: widget.diagnosis,
        medicines: widget.medicines,
        labTests: widget.labTests,
      );
    } finally {
      if (mounted) {
        setState(() => _downloading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Helper hint for pinch-to-zoom
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(LucideIcons.zoomIn, size: 14, color: c.textMuted),
            const SizedBox(width: Space.xs),
            AppText(
              'Pinch or scroll to zoom document preview',
              variant: TypeVariant.caption,
              color: c.textMuted,
            ),
          ],
        ),
        const SizedBox(height: Space.sm),

        // Zoomable and pannable prescription sheet canvas
        ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.55,
          ),
          child: Container(
            decoration: BoxDecoration(
              color: c.surfaceMuted,
              borderRadius: BorderRadius.circular(Radii.lg),
              border: Border.all(color: c.border),
            ),
            clipBehavior: Clip.antiAlias,
            child: InteractiveViewer(
              minScale: 0.8,
              maxScale: 3.0,
              boundaryMargin: const EdgeInsets.all(16),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(Space.md),
                child: _buildPrescriptionCard(context),
              ),
            ),
          ),
        ),

        const SizedBox(height: Space.lg),

        // Action Buttons: Download PDF and Close
        Row(
          children: [
            Expanded(
              flex: 3,
              child: AppButton(
                label: 'Download PDF',
                icon: LucideIcons.download,
                loading: _downloading,
                block: true,
                onPressed: _downloadPdf,
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              flex: 2,
              child: AppButton(
                label: 'Close',
                variant: ButtonVariant.secondary,
                block: true,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildPrescriptionCard(BuildContext context) {
    final c = context.care;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: c.borderStrong, width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Top Decorative Brand Bar
          Container(
            height: 6,
            decoration: BoxDecoration(
              color: c.brand(600),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(Radii.md - 1),
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(Space.lg),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 2. Clinic Header & Rx emblem
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: c.brand(50),
                        borderRadius: BorderRadius.circular(Radii.md),
                      ),
                      child: Icon(
                        LucideIcons.stethoscope,
                        color: c.brand(600),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          AppText(
                            'CARESATH HEALTHCARE NETWORK',
                            weight: AppFontWeight.extrabold,
                            color: c.brand(700),
                            variant: TypeVariant.body,
                          ),
                          AppText(
                            'Licensed Telemedicine & Home Health Practice',
                            variant: TypeVariant.caption,
                            color: c.textMuted,
                          ),
                          AppText(
                            'UAN: +92 42 111-227-372 · CareSaath Digital Clinic',
                            variant: TypeVariant.caption,
                            color: c.textMuted,
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: c.brand(50),
                        border: Border.all(color: c.brand(200)),
                        borderRadius: BorderRadius.circular(Radii.pill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(LucideIcons.fileCheck2,
                              size: 14, color: c.brand(700)),
                          const SizedBox(width: 4),
                          AppText(
                            'Rx #${widget.orderId}',
                            variant: TypeVariant.caption,
                            weight: AppFontWeight.bold,
                            color: c.brand(700),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const Divider(height: Space.xl),

                // 3. Doctor Details & Patient Metadata Box
                Container(
                  padding: const EdgeInsets.all(Space.md),
                  decoration: BoxDecoration(
                    color: c.surfaceMuted,
                    borderRadius: BorderRadius.circular(Radii.md),
                    border: Border.all(color: c.border),
                  ),
                  child: Column(
                    children: [
                      // Doctor Info Row
                      Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                AppText(
                                  widget.doctorName.isEmpty
                                      ? 'Dr. Consultant Physician'
                                      : widget.doctorName,
                                  weight: AppFontWeight.bold,
                                  variant: TypeVariant.body,
                                ),
                                AppText(
                                  widget.doctorQualifications,
                                  variant: TypeVariant.caption,
                                  color: c.textMuted,
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: c.feedback('success50'),
                              borderRadius: BorderRadius.circular(Radii.sm),
                              border: Border.all(
                                color: c.feedback('success200'),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  LucideIcons.badgeCheck,
                                  size: 13,
                                  color: c.feedback('success700'),
                                ),
                                const SizedBox(width: 4),
                                AppText(
                                  'PMDC: ${widget.doctorLicense}',
                                  variant: TypeVariant.caption,
                                  weight: AppFontWeight.bold,
                                  color: c.feedback('success700'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: Space.sm),
                      const Divider(height: 1),
                      const SizedBox(height: Space.sm),
                      // Patient Info Row
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppText(
                                'PATIENT',
                                variant: TypeVariant.caption,
                                weight: AppFontWeight.bold,
                                color: c.textMuted,
                              ),
                              AppText(
                                widget.patientName.isEmpty
                                    ? 'Patient'
                                    : widget.patientName,
                                weight: AppFontWeight.semibold,
                              ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppText(
                                'AGE / GENDER',
                                variant: TypeVariant.caption,
                                weight: AppFontWeight.bold,
                                color: c.textMuted,
                              ),
                              AppText(
                                widget.patientAgeGender,
                                weight: AppFontWeight.semibold,
                              ),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              AppText(
                                'DATE',
                                variant: TypeVariant.caption,
                                weight: AppFontWeight.bold,
                                color: c.textMuted,
                              ),
                              AppText(
                                widget.visitDate,
                                weight: AppFontWeight.semibold,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                // 4. Diagnosis section (if present)
                if (widget.diagnosis != null &&
                    widget.diagnosis!.trim().isNotEmpty) ...[
                  const SizedBox(height: Space.md),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: Space.md,
                      vertical: Space.sm,
                    ),
                    decoration: BoxDecoration(
                      color: c.brand(50).withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(Radii.sm),
                      border: Border.all(color: c.brand(100)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(LucideIcons.stethoscope,
                                size: 14, color: c.brand(600)),
                            const SizedBox(width: Space.xs),
                            AppText(
                              'CLINICAL DIAGNOSIS',
                              variant: TypeVariant.caption,
                              weight: AppFontWeight.bold,
                              color: c.brand(700),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        AppText(
                          widget.diagnosis!.trim(),
                          weight: AppFontWeight.semibold,
                          variant: TypeVariant.body,
                        ),
                      ],
                    ),
                  ),
                ],

                const SizedBox(height: Space.lg),

                // 5. Prescribed Medications (Rx)
                Row(
                  children: [
                    AppText(
                      'Rx',
                      variant: TypeVariant.lead,
                      weight: AppFontWeight.extrabold,
                      color: c.brand(700),
                    ),
                    const SizedBox(width: Space.xs),
                    AppText(
                      'PRESCRIBED MEDICATIONS',
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.bold,
                      color: c.textMuted,
                    ),
                  ],
                ),
                const SizedBox(height: Space.xs),

                if (widget.medicines.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: Space.sm),
                    child: AppText(
                      'No oral medications prescribed.',
                      variant: TypeVariant.small,
                      color: c.textMuted,
                    ),
                  )
                else
                  for (var i = 0; i < widget.medicines.length; i++) ...[
                    _buildMedicineRow(context, i + 1, widget.medicines[i]),
                    if (i < widget.medicines.length - 1)
                      const Divider(height: Space.md),
                  ],

                // 6. Lab Tests section
                if (widget.labTests.isNotEmpty) ...[
                  const SizedBox(height: Space.lg),
                  Row(
                    children: [
                      Icon(LucideIcons.flaskConical,
                          size: 16, color: c.feedback('info600')),
                      const SizedBox(width: Space.xs),
                      AppText(
                        'LABORATORY INVESTIGATIONS ORDERED',
                        variant: TypeVariant.caption,
                        weight: AppFontWeight.bold,
                        color: c.feedback('info700'),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.sm),
                  for (var j = 0; j < widget.labTests.length; j++) ...[
                    _buildLabTestRow(context, j + 1, widget.labTests[j]),
                    if (j < widget.labTests.length - 1)
                      const Divider(height: Space.sm),
                  ],
                ],

                const SizedBox(height: Space.xl),

                // 7. Doctor Digital Stamp / Signature Block
                Container(
                  padding: const EdgeInsets.all(Space.md),
                  decoration: BoxDecoration(
                    color: c.surfaceMuted,
                    borderRadius: BorderRadius.circular(Radii.md),
                    border: Border.all(color: c.feedback('success200')),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: c.feedback('success50'),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          LucideIcons.shieldCheck,
                          color: c.feedback('success600'),
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: Space.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            AppText(
                              'DIGITALLY CERTIFIED & SIGNED',
                              variant: TypeVariant.caption,
                              weight: AppFontWeight.bold,
                              color: c.feedback('success700'),
                            ),
                            AppText(
                              'Verified by ${widget.doctorName} (${widget.doctorLicense})',
                              variant: TypeVariant.caption,
                              color: c.textMuted,
                            ),
                            AppText(
                              'Valid across all licensed pharmacies in Pakistan',
                              variant: TypeVariant.caption,
                              color: c.textMuted,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMedicineRow(
      BuildContext context, int index, PrescriptionMedicineItem m) {
    final c = context.care;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: c.brand(50),
              shape: BoxShape.circle,
            ),
            child: AppText(
              '$index',
              variant: TypeVariant.caption,
              weight: AppFontWeight.bold,
              color: c.brand(700),
            ),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: AppText(
                        m.dosage != null && m.dosage!.isNotEmpty
                            ? '${m.name} (${m.dosage})'
                            : m.name,
                        weight: AppFontWeight.bold,
                        variant: TypeVariant.body,
                      ),
                    ),
                    if (m.duration != null && m.duration!.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: c.surfaceMuted,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: c.border),
                        ),
                        child: AppText(
                          m.duration!,
                          variant: TypeVariant.caption,
                          weight: AppFontWeight.semibold,
                          color: c.textMuted,
                        ),
                      ),
                  ],
                ),
                if (m.frequency != null && m.frequency!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  AppText(
                    'Frequency: ${m.frequency}',
                    variant: TypeVariant.small,
                    color: c.textMuted,
                  ),
                ],
                if (m.instructions != null && m.instructions!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  AppText(
                    'Instructions: ${m.instructions}',
                    variant: TypeVariant.caption,
                    color: c.feedback('info700'),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLabTestRow(
      BuildContext context, int index, PrescriptionLabItem t) {
    final c = context.care;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2, right: Space.sm),
            child: Icon(
              LucideIcons.flaskConical,
              size: 15,
              color: c.feedback('info600'),
            ),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText(
                  t.name,
                  weight: AppFontWeight.bold,
                  variant: TypeVariant.body,
                ),
                if (t.instructions != null && t.instructions!.isNotEmpty)
                  AppText(
                    t.instructions!,
                    variant: TypeVariant.caption,
                    color: c.textMuted,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
