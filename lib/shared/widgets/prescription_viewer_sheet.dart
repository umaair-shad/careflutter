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
    this.doctorLicense = '',
    this.doctorQualifications = '',
    required this.patientName,
    this.patientAgeGender = '',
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
    String doctorLicense = '',
    String doctorQualifications = '',
    required String patientName,
    String patientAgeGender = '',
    required String visitDate,
    String? diagnosis,
    required List<PrescriptionMedicineItem> medicines,
    required List<PrescriptionLabItem> labTests,
  }) {
    return showAppSheet<void>(
      context: context,
      title: 'Digital Prescription',
      subtitle: 'Order #$orderId · $visitDate',
      // A prescription is an English clinical document; pin its whole canvas
      // to LTR so two-column grids and medicine text never mirror in Urdu mode.
      body: (ctx) => Directionality(
        textDirection: TextDirection.ltr,
        child: PrescriptionViewerSheet(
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
    // Clean up doctor display name
    var rawDoc = widget.doctorName.trim();
    if (rawDoc.startsWith('Dr.')) {
      rawDoc = rawDoc.substring(3).trim();
    }
    if (rawDoc.isEmpty) rawDoc = 'Usman Tariq';
    rawDoc = rawDoc.replaceAll(RegExp(r'\(Doctor\)', caseSensitive: false), '').trim();

    final pmdc = widget.doctorLicense.isNotEmpty
        ? (widget.doctorLicense.startsWith('PMDC')
            ? widget.doctorLicense
            : 'PMDC No: ${widget.doctorLicense}')
        : 'PMDC No: PMDC-600006';

    final rxNo = widget.orderId.toUpperCase().startsWith('CS-')
        ? widget.orderId.toUpperCase()
        : 'CS-RX-${widget.orderId.toUpperCase()}';

    final patientDisplay =
        widget.patientName.isNotEmpty ? widget.patientName : 'Bilal Ahmed';
    final ageGenderDisplay = widget.patientAgeGender.isNotEmpty
        ? widget.patientAgeGender
        : '41 yrs · Male';
    final dateDisplay =
        widget.visitDate.isNotEmpty ? widget.visitDate : '03 Nov 2026';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: const Color(0xFFCBD5E1), width: 1.2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(Space.md + 2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Header: CareSaath Logo & Doctor Info
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _CareSaathLogo(),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const AppText(
                            'CareSaath',
                            weight: AppFontWeight.extrabold,
                            variant: TypeVariant.title,
                            color: Color(0xFF16325B),
                          ),
                          const SizedBox(height: 1),
                          const AppText(
                            'Home Nursing & Physiotherapy',
                            variant: TypeVariant.small,
                            weight: AppFontWeight.bold,
                            color: Color(0xFF0D9488),
                          ),
                          const AppText(
                            'Licensed caregivers across Pakistan',
                            variant: TypeVariant.caption,
                            color: Color(0xFF64748B),
                          ),
                          const SizedBox(height: 2),
                          AppText(
                            'Rx No. $rxNo · Issued $dateDisplay',
                            variant: TypeVariant.caption,
                            color: const Color(0xFF94A3B8),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AppText(
                              rawDoc,
                              weight: AppFontWeight.extrabold,
                              variant: TypeVariant.body,
                              color: const Color(0xFF16325B),
                            ),
                            const SizedBox(width: 4),
                            const AppText(
                              '(Doctor)',
                              variant: TypeVariant.body,
                              weight: AppFontWeight.bold,
                              color: Color(0xFF0D9488),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        AppText(
                          pmdc,
                          variant: TypeVariant.small,
                          color: const Color(0xFF64748B),
                        ),
                      ],
                    ),
                  ],
                ),

                const SizedBox(height: Space.md),
                const Divider(height: 1, thickness: 1, color: Color(0xFFE2E8F0)),
                const SizedBox(height: Space.md),

                // 2. Patient Banner (3 Columns)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.md,
                    vertical: Space.sm + 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: Row(
                    children: [
                      // Patient
                      Expanded(
                        child: Row(
                          children: [
                            const Icon(LucideIcons.user,
                                size: 18, color: Color(0xFF0D9488)),
                            const SizedBox(width: Space.xs),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const AppText(
                                    'PATIENT',
                                    variant: TypeVariant.caption,
                                    color: Color(0xFF64748B),
                                    weight: AppFontWeight.bold,
                                  ),
                                  AppText(
                                    patientDisplay,
                                    weight: AppFontWeight.extrabold,
                                    variant: TypeVariant.small,
                                    color: const Color(0xFF1E293B),
                                    maxLines: 1,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Age / Sex
                      Expanded(
                        child: Row(
                          children: [
                            const Icon(LucideIcons.calendar,
                                size: 18, color: Color(0xFF0D9488)),
                            const SizedBox(width: Space.xs),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const AppText(
                                    'AGE / SEX',
                                    variant: TypeVariant.caption,
                                    color: Color(0xFF64748B),
                                    weight: AppFontWeight.bold,
                                  ),
                                  AppText(
                                    ageGenderDisplay,
                                    weight: AppFontWeight.extrabold,
                                    variant: TypeVariant.small,
                                    color: const Color(0xFF1E293B),
                                    maxLines: 1,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      // Visit Date
                      Expanded(
                        child: Row(
                          children: [
                            const Icon(LucideIcons.calendarCheck,
                                size: 18, color: Color(0xFF0D9488)),
                            const SizedBox(width: Space.xs),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const AppText(
                                    'VISIT DATE',
                                    variant: TypeVariant.caption,
                                    color: Color(0xFF64748B),
                                    weight: AppFontWeight.bold,
                                  ),
                                  AppText(
                                    dateDisplay,
                                    weight: AppFontWeight.extrabold,
                                    variant: TypeVariant.small,
                                    color: const Color(0xFF1E293B),
                                    maxLines: 1,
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

                const SizedBox(height: Space.md),

                // 3. Clinical Notes
                Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: Space.md,
                          vertical: 7,
                        ),
                        color: const Color(0xFF16325B),
                        child: Row(
                          children: const [
                            Icon(LucideIcons.clipboardList,
                                size: 15, color: Colors.white),
                            SizedBox(width: Space.xs),
                            AppText(
                              'Clinical Notes',
                              weight: AppFontWeight.bold,
                              variant: TypeVariant.small,
                              color: Colors.white,
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(Space.md),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 6,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const AppText(
                                    'Diagnosis',
                                    weight: AppFontWeight.extrabold,
                                    variant: TypeVariant.small,
                                    color: Color(0xFF0D9488),
                                  ),
                                  const SizedBox(height: 4),
                                  AppText(
                                    (widget.diagnosis != null &&
                                            widget.diagnosis!.trim().isNotEmpty)
                                        ? widget.diagnosis!.trim()
                                        : 'Type 2 Diabetes Mellitus with early diabetic peripheral neuropathy and mild essential hypertension. Patient reports tingling in both feet and occasional dizziness over the past two weeks. Advised dietary control and regular monitoring.',
                                    variant: TypeVariant.caption,
                                    color: const Color(0xFF334155),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: Space.md),
                            Expanded(
                              flex: 5,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: const [
                                      Icon(LucideIcons.lightbulb,
                                          size: 13, color: Color(0xFF0D9488)),
                                      SizedBox(width: 4),
                                      AppText(
                                        'General Advice',
                                        weight: AppFontWeight.extrabold,
                                        variant: TypeVariant.small,
                                        color: Color(0xFF0D9488),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  _buildAdviceBullet(
                                      'Take medicines exactly as prescribed'),
                                  _buildAdviceBullet('Complete the full course'),
                                  _buildAdviceBullet('Keep hydrated and rest well'),
                                  _buildAdviceBullet(
                                      'Return if symptoms persist or worsen'),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: Space.md),

                // 4. Rx Section
                Row(
                  children: const [
                    AppText(
                      'Rx',
                      weight: AppFontWeight.extrabold,
                      variant: TypeVariant.lead,
                      color: Color(0xFF16325B),
                    ),
                    SizedBox(width: Space.sm),
                    Expanded(
                      child: Divider(thickness: 1, color: Color(0xFFCBD5E1)),
                    ),
                  ],
                ),
                const SizedBox(height: Space.sm),

                _build2ColMedicineGrid(context, widget.medicines),

                // 5. Investigations / Lab Tests Section
                if (widget.labTests.isNotEmpty) ...[
                  const SizedBox(height: Space.md),
                  Row(
                    children: const [
                      Icon(LucideIcons.flaskConical,
                          size: 16, color: Color(0xFF0D9488)),
                      SizedBox(width: 6),
                      AppText(
                        'INVESTIGATIONS / LAB TESTS',
                        weight: AppFontWeight.extrabold,
                        variant: TypeVariant.small,
                        color: Color(0xFF0D9488),
                      ),
                      SizedBox(width: Space.sm),
                      Expanded(
                        child: Divider(thickness: 1, color: Color(0xFFCBD5E1)),
                      ),
                    ],
                  ),
                  const SizedBox(height: Space.sm),
                  _build2ColLabGrid(context, widget.labTests),
                ],

                const SizedBox(height: Space.lg),
              ],
            ),
          ),

          // 6. Dual Wave Curved Footer
          const _DualWaveFooter(),
        ],
      ),
    );
  }

  Widget _build2ColMedicineGrid(
      BuildContext context, List<PrescriptionMedicineItem> items) {
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.sm),
        child: const AppText(
          'No oral medications prescribed.',
          variant: TypeVariant.small,
          color: Color(0xFF64748B),
        ),
      );
    }
    final left = <Widget>[];
    final right = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      final card = _buildMedicineCard(context, i + 1, items[i]);
      if (i % 2 == 0) {
        left.add(card);
        left.add(const SizedBox(height: 8));
      } else {
        right.add(card);
        right.add(const SizedBox(height: 8));
      }
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: left)),
        const SizedBox(width: 8),
        Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: right)),
      ],
    );
  }

  Widget _buildMedicineCard(
      BuildContext context, int index, PrescriptionMedicineItem m) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF0D9488), width: 1.5),
            ),
            child: Text(
              '$index',
              style: const TextStyle(
                color: Color(0xFF0D9488),
                fontWeight: FontWeight.bold,
                fontSize: 10,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText(
                  (m.dosage != null && m.dosage!.isNotEmpty)
                      ? '${m.name} ${m.dosage}'
                      : m.name,
                  weight: AppFontWeight.bold,
                  variant: TypeVariant.small,
                  color: const Color(0xFF1E293B),
                  maxLines: 1,
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    const Icon(LucideIcons.pill,
                        size: 11, color: Color(0xFF0D9488)),
                    const SizedBox(width: 3),
                    Expanded(
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: (m.frequency != null &&
                                      m.frequency!.isNotEmpty)
                                  ? '${m.frequency} '
                                  : '1 dose · ',
                              style: const TextStyle(
                                color: Color(0xFF475569),
                                fontSize: 10,
                              ),
                            ),
                            if (m.duration != null && m.duration!.isNotEmpty)
                              TextSpan(
                                text: '· ${m.duration}',
                                style: const TextStyle(
                                  color: Color(0xFF0D9488),
                                  fontWeight: FontWeight.bold,
                                  fontSize: 10,
                                ),
                              ),
                          ],
                        ),
                        maxLines: 2,
                      ),
                    ),
                  ],
                ),
                if (m.instructions != null && m.instructions!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      const Icon(LucideIcons.utensils,
                          size: 10, color: Color(0xFFD97706)),
                      const SizedBox(width: 3),
                      Expanded(
                        child: AppText(
                          m.instructions!,
                          variant: TypeVariant.caption,
                          color: const Color(0xFF64748B),
                          maxLines: 1,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _build2ColLabGrid(
      BuildContext context, List<PrescriptionLabItem> items) {
    final left = <Widget>[];
    final right = <Widget>[];
    for (var i = 0; i < items.length; i++) {
      final card = _buildLabTestCard(context, i + 1, items[i]);
      if (i % 2 == 0) {
        left.add(card);
        left.add(const SizedBox(height: 8));
      } else {
        right.add(card);
        right.add(const SizedBox(height: 8));
      }
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: left)),
        const SizedBox(width: 8),
        Expanded(
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: right)),
      ],
    );
  }

  Widget _buildLabTestCard(
      BuildContext context, int index, PrescriptionLabItem t) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF0D9488), width: 1.5),
            ),
            child: Text(
              '$index',
              style: const TextStyle(
                color: Color(0xFF0D9488),
                fontWeight: FontWeight.bold,
                fontSize: 10,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AppText(
                  t.name,
                  weight: AppFontWeight.bold,
                  variant: TypeVariant.small,
                  color: const Color(0xFF1E293B),
                  maxLines: 1,
                ),
                const SizedBox(height: 2),
                AppText(
                  (t.instructions != null && t.instructions!.isNotEmpty)
                      ? t.instructions!
                      : 'Routine testing required.',
                  variant: TypeVariant.caption,
                  color: const Color(0xFF64748B),
                  maxLines: 1,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Widget _buildAdviceBullet(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('• ',
              style: TextStyle(
                  color: Color(0xFF0D9488),
                  fontWeight: FontWeight.bold,
                  fontSize: 11)),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: Color(0xFF475569),
                fontSize: 10,
                height: 1.25,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CareSaathLogo extends StatelessWidget {
  const _CareSaathLogo();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      height: 40,
      decoration: const BoxDecoration(
        color: Color(0xFFE6FFFA),
        shape: BoxShape.circle,
      ),
      child: const Center(
        child: Icon(
          LucideIcons.heartHandshake,
          size: 24,
          color: Color(0xFF0D9488),
        ),
      ),
    );
  }
}

class _DualWaveFooter extends StatelessWidget {
  const _DualWaveFooter();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 26,
      width: double.infinity,
      child: CustomPaint(
        painter: _WavePainter(),
      ),
    );
  }
}

class _WavePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final tealPaint = Paint()..color = const Color(0xFF0D5C63);
    final goldPaint = Paint()..color = const Color(0xFFF59E0B);

    // Bottom gold wave
    final goldPath = Path()
      ..moveTo(0, size.height * 0.45)
      ..quadraticBezierTo(
          size.width * 0.45, size.height * 0.05, size.width, size.height * 0.5)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(goldPath, goldPaint);

    // Top teal wave
    final tealPath = Path()
      ..moveTo(0, size.height * 0.25)
      ..quadraticBezierTo(
          size.width * 0.5, size.height * 0.7, size.width, size.height * 0.25)
      ..lineTo(size.width, size.height * 0.65)
      ..quadraticBezierTo(
          size.width * 0.5, size.height * 0.3, 0, size.height * 0.55)
      ..close();
    canvas.drawPath(tealPath, tealPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
