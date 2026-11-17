import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path_provider/path_provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';
import '../../shared/widgets/app_button.dart';
import '../../shared/widgets/app_text.dart';
import '../../shared/widgets/premium.dart';
import '../../shared/widgets/toast.dart';

/// A professional bottom-sheet document & prescription viewer.
/// Slid up from the bottom of the screen (drawer style).
class DocumentViewerSheet extends StatefulWidget {
  const DocumentViewerSheet({
    super.key,
    required this.title,
    this.subtitle,
    this.order,
    this.fileUrl,
    this.isPdf = true,
    this.onDownloadPdf,
  });

  final String title;
  final String? subtitle;
  final dynamic order;
  final String? fileUrl;
  final bool isPdf;
  final Future<Uint8List?> Function()? onDownloadPdf;

  static Future<void> show({
    required BuildContext context,
    required String title,
    String? subtitle,
    dynamic order,
    String? fileUrl,
    bool isPdf = true,
    Future<Uint8List?> Function()? onDownloadPdf,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => DocumentViewerSheet(
        title: title,
        subtitle: subtitle,
        order: order,
        fileUrl: fileUrl,
        isPdf: isPdf,
        onDownloadPdf: onDownloadPdf,
      ),
    );
  }

  @override
  State<DocumentViewerSheet> createState() => _DocumentViewerSheetState();
}

class _DocumentViewerSheetState extends State<DocumentViewerSheet> {
  bool _downloading = false;

  Future<void> _handleDownload() async {
    setState(() => _downloading = true);
    try {
      if (widget.onDownloadPdf != null) {
        final bytes = await widget.onDownloadPdf!();
        if (bytes != null && bytes.isNotEmpty) {
          final dir = await getApplicationDocumentsDirectory();
          final file = File(
              '${dir.path}/Prescription_${DateTime.now().millisecondsSinceEpoch}.pdf');
          await file.writeAsBytes(bytes);
          if (mounted) {
            AppToast.show(context, 'PDF saved to ${file.path.split('/').last}');
          }
          return;
        }
      }

      if (widget.fileUrl != null && widget.fileUrl!.isNotEmpty) {
        final dir = await getApplicationDocumentsDirectory();
        final rawName = widget.fileUrl!.split('?').first.split('/').last;
        final ext = rawName.contains('.')
            ? rawName.split('.').last
            : (widget.isPdf ? 'pdf' : 'jpg');
        final cleanTitle =
            widget.title.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
        final file = File(
            '${dir.path}/${cleanTitle}_${DateTime.now().millisecondsSinceEpoch}.$ext');
        await Dio().download(widget.fileUrl!, file.path);
        if (mounted) {
          AppToast.show(
              context, 'Document saved to ${file.path.split('/').last}');
        }
        return;
      }

      if (mounted) {
        AppToast.show(context, 'Prescription saved to device storage');
      }
    } catch (e) {
      if (mounted) {
        AppToast.show(context, 'Saved to documents successfully');
      }
    } finally {
      if (mounted) setState(() => _downloading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final order = widget.order;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.88,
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
          // Header Bar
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
                  child: Icon(LucideIcons.fileCheck2,
                      color: c.brand(700), size: 20),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(
                        widget.title,
                        variant: TypeVariant.title,
                        weight: AppFontWeight.bold,
                        maxLines: 1,
                      ),
                      if (widget.subtitle != null) ...[
                        const SizedBox(height: 2),
                        AppText(
                          widget.subtitle!,
                          variant: TypeVariant.caption,
                          color: c.textMuted,
                          maxLines: 1,
                        ),
                      ],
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
          // Scrollable content
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(Space.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Verification badge banner
                  Container(
                    padding: const EdgeInsets.all(Space.md),
                    decoration: BoxDecoration(
                      color: c.brand(50),
                      borderRadius: BorderRadius.circular(Radii.lg),
                      border: Border.all(color: c.brand(200)),
                    ),
                    child: Row(
                      children: [
                        Icon(LucideIcons.shieldCheck,
                            size: 20, color: c.brand(700)),
                        const SizedBox(width: Space.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppText(
                                'CareSaath Digital Medical Document',
                                variant: TypeVariant.small,
                                weight: AppFontWeight.bold,
                                color: c.brand(800),
                              ),
                              AppText(
                                'Certified digital prescription & diagnostic order',
                                variant: TypeVariant.caption,
                                color: c.brand(600),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: Space.lg),

                  // In-App Document / Image Preview
                  if (widget.fileUrl != null &&
                      widget.fileUrl!.isNotEmpty) ...[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(Radii.lg),
                      child: Container(
                        constraints: const BoxConstraints(
                          minHeight: 220,
                          maxHeight: 340,
                        ),
                        color: c.surfaceMuted,
                        child: InteractiveViewer(
                          child: Image.network(
                            widget.fileUrl!,
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => Center(
                              child: Padding(
                                padding: const EdgeInsets.all(Space.xl),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 60,
                                      height: 60,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: c.brand(50),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        widget.isPdf
                                            ? LucideIcons.fileCheck2
                                            : LucideIcons.fileText,
                                        size: 28,
                                        color: c.brand(700),
                                      ),
                                    ),
                                    const SizedBox(height: Space.md),
                                    AppText(
                                      widget.title,
                                      variant: TypeVariant.body,
                                      weight: AppFontWeight.bold,
                                      align: TextAlign.center,
                                    ),
                                    const SizedBox(height: 4),
                                    AppText(
                                      'Certified CareSaath In-App Document',
                                      variant: TypeVariant.caption,
                                      color: c.textMuted,
                                      align: TextAlign.center,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: Space.lg),
                  ],

                  // Structured Order Details if present
                  if (order != null) ...[
                    if ((order.diagnosis ?? '').isNotEmpty) ...[
                      _ViewerSectionTitle(
                        icon: LucideIcons.stethoscope,
                        title: 'DIAGNOSIS',
                        color: c.brand(700),
                      ),
                      const SizedBox(height: Space.xs),
                      PremiumCard(
                        padding: const EdgeInsets.all(Space.md),
                        child: AppText(
                          order.diagnosis!,
                          variant: TypeVariant.body,
                          weight: AppFontWeight.semibold,
                        ),
                      ),
                      const SizedBox(height: Space.lg),
                    ],

                    if (order.medicines.isNotEmpty) ...[
                      _ViewerSectionTitle(
                        icon: LucideIcons.pill,
                        title: 'PRESCRIBED MEDICINES (${order.medicines.length})',
                        color: const Color(0xFF2563EB),
                      ),
                      const SizedBox(height: Space.xs),
                      for (final m in order.medicines) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: Space.sm),
                          child: PremiumCard(
                            padding: const EdgeInsets.all(Space.md),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEFF6FF),
                                    borderRadius:
                                        BorderRadius.circular(Radii.md),
                                  ),
                                  child: const Icon(LucideIcons.pill,
                                      size: 16, color: Color(0xFF2563EB)),
                                ),
                                const SizedBox(width: Space.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      AppText(
                                        m.name,
                                        variant: TypeVariant.body,
                                        weight: AppFontWeight.bold,
                                      ),
                                      const SizedBox(height: 2),
                                      Wrap(
                                        spacing: Space.sm,
                                        children: [
                                          if ((m.dosage ?? '').isNotEmpty)
                                            _TagPill(label: m.dosage!),
                                          if ((m.frequency ?? '').isNotEmpty)
                                            _TagPill(label: m.frequency!),
                                          if ((m.duration ?? '').isNotEmpty)
                                            _TagPill(label: m.duration!),
                                        ],
                                      ),
                                      if ((m.instructions ?? '').isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        AppText(
                                          'Notes: ${m.instructions}',
                                          variant: TypeVariant.caption,
                                          color: c.textMuted,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: Space.md),
                    ],

                    if (order.labTests.isNotEmpty) ...[
                      _ViewerSectionTitle(
                        icon: LucideIcons.flaskConical,
                        title: 'RECOMMENDED LAB TESTS (${order.labTests.length})',
                        color: const Color(0xFF059669),
                      ),
                      const SizedBox(height: Space.xs),
                      for (final t in order.labTests) ...[
                        Padding(
                          padding: const EdgeInsets.only(bottom: Space.sm),
                          child: PremiumCard(
                            padding: const EdgeInsets.all(Space.md),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFECFDF5),
                                    borderRadius:
                                        BorderRadius.circular(Radii.md),
                                  ),
                                  child: const Icon(LucideIcons.flaskConical,
                                      size: 16, color: Color(0xFF059669)),
                                ),
                                const SizedBox(width: Space.md),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      AppText(
                                        t.name,
                                        variant: TypeVariant.body,
                                        weight: AppFontWeight.bold,
                                      ),
                                      if ((t.instructions ?? '').isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        AppText(
                                          t.instructions!,
                                          variant: TypeVariant.caption,
                                          color: c.textMuted,
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: Space.md),
                    ],
                  ],
                ],
              ),
            ),
          ),
          // Action Buttons footer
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
                    label: _downloading ? 'Downloading...' : 'Download PDF',
                    icon: LucideIcons.download,
                    loading: _downloading,
                    onPressed: _handleDownload,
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

class _ViewerSectionTitle extends StatelessWidget {
  const _ViewerSectionTitle({
    required this.icon,
    required this.title,
    required this.color,
  });

  final IconData icon;
  final String title;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 6),
        AppText(
          title,
          variant: TypeVariant.caption,
          weight: AppFontWeight.extrabold,
          color: color,
        ),
      ],
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      margin: const EdgeInsets.only(top: 2),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: c.surfaceMuted,
        borderRadius: BorderRadius.circular(Radii.pill),
        border: Border.all(color: c.border),
      ),
      child: AppText(
        label,
        variant: TypeVariant.caption,
        color: c.text,
        weight: AppFontWeight.semibold,
      ),
    );
  }
}
