import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/network/api_error.dart';
import '../data/caregiver_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/toast.dart';

const _reportReasons = [
  'Disrespectful or abusive behavior',
  'Unsafe home environment',
  'Payment refusal or dispute',
  'False booking / no-show',
  'Other concern',
];

/// Caregiver / Doctor section to view a customer's star rating, rate & review
/// the customer (5 stars + comment), and report the customer account to Admin.
class CustomerRatingReportSection extends ConsumerStatefulWidget {
  const CustomerRatingReportSection({
    super.key,
    required this.customerId,
    required this.customerName,
    this.visitId,
    this.teleconsultationId,
    required this.canRate,
  });

  final String customerId;
  final String customerName;
  final String? visitId;
  final String? teleconsultationId;
  final bool canRate;

  @override
  ConsumerState<CustomerRatingReportSection> createState() =>
      _CustomerRatingReportSectionState();
}

class _CustomerRatingReportSectionState
    extends ConsumerState<CustomerRatingReportSection> {
  double _avg = 0;
  int _count = 0;
  int _stars = 5;
  final _commentCtrl = TextEditingController();
  bool _ratingBusy = false;
  int? _submittedStars;

  bool _showReport = false;
  String _reportReason = _reportReasons.first;
  final _reportDetailsCtrl = TextEditingController();
  bool _reportBusy = false;
  bool _reported = false;

  @override
  void initState() {
    super.initState();
    _loadRating();
  }

  @override
  void dispose() {
    _commentCtrl.dispose();
    _reportDetailsCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadRating() async {
    if (widget.customerId.isEmpty) return;
    try {
      final dio = ref.read(caregiverDioProvider);
      final res = await dio.get<dynamic>(
        '/caregiver/customers/${widget.customerId}/rating',
      );
      final data = res.data is Map
          ? Map<String, dynamic>.from(res.data as Map)
          : const <String, dynamic>{};
      if (!mounted) return;
      final reviews = (data['reviews'] as List?) ?? const [];
      int? existing;
      for (final r in reviews) {
        if (r is Map) {
          if ((widget.visitId != null && r['visitId'] == widget.visitId) ||
              (widget.teleconsultationId != null &&
                  r['teleconsultationId'] == widget.teleconsultationId)) {
            existing = (r['rating'] as num?)?.toInt();
            break;
          }
        }
      }
      setState(() {
        _avg = (data['ratingAverage'] as num?)?.toDouble() ?? 0;
        _count = (data['ratingCount'] as num?)?.toInt() ?? 0;
        if (existing != null) _submittedStars = existing;
      });
    } catch (_) {
      // Non-blocking rating badge fetch.
    }
  }

  Future<void> _submitRating() async {
    setState(() => _ratingBusy = true);
    try {
      final dio = ref.read(caregiverDioProvider);
      final path = widget.visitId != null
          ? '/caregiver/visits/${widget.visitId}/rate-customer'
          : '/caregiver/teleconsultations/${widget.teleconsultationId}/rate-customer';
      await dio.post<dynamic>(path, data: {
        'rating': _stars,
        if (_commentCtrl.text.trim().isNotEmpty)
          'comment': _commentCtrl.text.trim(),
      });
      if (!mounted) return;
      setState(() => _submittedStars = _stars);
      AppToast.show(context, 'Customer rating submitted!');
      await _loadRating();
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } catch (e) {
      if (mounted) AppToast.show(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _ratingBusy = false);
    }
  }

  Future<void> _submitReport() async {
    setState(() => _reportBusy = true);
    try {
      final dio = ref.read(caregiverDioProvider);
      await dio.post<dynamic>('/caregiver/report-customer', data: {
        'customerId': widget.customerId,
        if (widget.visitId != null) 'visitId': widget.visitId,
        if (widget.teleconsultationId != null)
          'teleconsultationId': widget.teleconsultationId,
        'reason': _reportReason,
        if (_reportDetailsCtrl.text.trim().isNotEmpty)
          'details': _reportDetailsCtrl.text.trim(),
      });
      if (!mounted) return;
      setState(() {
        _reported = true;
        _showReport = false;
      });
      _reportDetailsCtrl.clear();
      AppToast.show(context, 'Account report submitted to Admin safety team.');
    } on ApiError catch (e) {
      if (mounted) AppToast.show(context, e.message, error: true);
    } catch (e) {
      if (mounted) AppToast.show(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _reportBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: c.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppText(
                      'CUSTOMER RATING',
                      variant: TypeVariant.caption,
                      weight: AppFontWeight.extrabold,
                      color: c.textMuted,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Flexible(
                          child: AppText(
                            widget.customerName.isNotEmpty
                                ? widget.customerName
                                : 'Customer',
                            variant: TypeVariant.body,
                            weight: AppFontWeight.extrabold,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: _count > 0 ? c.accent(50) : c.surfaceMuted,
                            borderRadius: BorderRadius.circular(Radii.pill),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (_count > 0) ...[
                                Icon(Icons.star_rounded,
                                    size: 14, color: c.accent(500)),
                                const SizedBox(width: 3),
                              ],
                              AppText(
                                _count > 0
                                    ? '${_avg.toStringAsFixed(1)} ($_count)'
                                    : 'New',
                                variant: TypeVariant.caption,
                                weight: AppFontWeight.bold,
                                color:
                                    _count > 0 ? c.accent(700) : c.textMuted,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              TextButton.icon(
                onPressed: _reported
                    ? null
                    : () => setState(() => _showReport = !_showReport),
                icon: Icon(LucideIcons.flag,
                    size: 14, color: c.feedback('danger600')),
                label: AppText(
                  _reported ? 'Reported' : 'Report',
                  variant: TypeVariant.caption,
                  weight: AppFontWeight.bold,
                  color: c.feedback('danger600'),
                ),
              ),
            ],
          ),
          if (_showReport) ...[
            const SizedBox(height: Space.md),
            Container(
              padding: const EdgeInsets.all(Space.md),
              decoration: BoxDecoration(
                color: c.feedback('danger50'),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppText(
                    'Report this customer account to Admin',
                    variant: TypeVariant.small,
                    weight: AppFontWeight.extrabold,
                    color: c.feedback('danger700'),
                  ),
                  const SizedBox(height: Space.sm),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final r in _reportReasons)
                        GestureDetector(
                          onTap: () => setState(() => _reportReason = r),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: _reportReason == r
                                  ? c.feedback('danger600')
                                  : c.surface,
                              borderRadius: BorderRadius.circular(Radii.pill),
                              border: Border.all(color: c.border),
                            ),
                            child: AppText(
                              r,
                              variant: TypeVariant.caption,
                              weight: AppFontWeight.bold,
                              color:
                                  _reportReason == r ? Colors.white : c.text,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: Space.sm),
                  AppTextField(
                    controller: _reportDetailsCtrl,
                    hint: 'Share details for Admin review…',
                    maxLines: 2,
                  ),
                  const SizedBox(height: Space.sm),
                  AppButton(
                    label: 'Submit Report',
                    variant: ButtonVariant.danger,
                    loading: _reportBusy,
                    block: true,
                    onPressed: _reportBusy ? null : _submitReport,
                  ),
                ],
              ),
            ),
          ],
          if (_submittedStars != null) ...[
            const SizedBox(height: Space.md),
            Container(
              padding: const EdgeInsets.all(Space.md),
              decoration: BoxDecoration(
                color: c.brand(50),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Row(
                children: [
                  Icon(LucideIcons.circleCheck, size: 16, color: c.brand(700)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AppText(
                      'You rated this customer $_submittedStars / 5 ★',
                      variant: TypeVariant.small,
                      weight: AppFontWeight.bold,
                      color: c.brand(800),
                    ),
                  ),
                ],
              ),
            ),
          ] else if (widget.canRate) ...[
            const SizedBox(height: Space.md),
            Divider(color: c.border, height: 1),
            const SizedBox(height: Space.md),
            AppText(
              'Rate your experience with this customer',
              variant: TypeVariant.small,
              weight: AppFontWeight.bold,
            ),
            const SizedBox(height: Space.xs),
            Row(
              children: [
                for (var n = 1; n <= 5; n++)
                  IconButton(
                    onPressed: () => setState(() => _stars = n),
                    icon: Icon(
                      Icons.star_rounded,
                      size: 30,
                      color: n <= _stars ? c.accent(500) : c.border,
                    ),
                  ),
                AppText(
                  '$_stars / 5',
                  variant: TypeVariant.small,
                  weight: AppFontWeight.extrabold,
                ),
              ],
            ),
            const SizedBox(height: Space.xs),
            AppTextField(
              controller: _commentCtrl,
              hint: 'Optional review about the customer…',
              maxLines: 2,
            ),
            const SizedBox(height: Space.md),
            AppButton(
              label: 'Submit Customer Rating',
              block: true,
              loading: _ratingBusy,
              onPressed: _ratingBusy ? null : _submitRating,
            ),
          ],
        ],
      ),
    );
  }
}
