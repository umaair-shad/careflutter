import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../core/theme/app_theme.dart';
import '../../core/theme/spacing.dart';
import '../../core/theme/typography.dart';
import 'app_button.dart';
import 'app_fields.dart';
import 'app_sheet.dart';
import 'app_text.dart';
import 'app_text_field.dart';

/// An option item for filter chips in [AppListingFilterSheet].
class FilterOption<T> {
  const FilterOption(this.value, this.label, {this.icon});
  final T value;
  final String label;
  final IconData? icon;
}

/// Result returned when applying filters in [AppListingFilterSheet].
class ListingFilterResult<TStatus, TSort> {
  const ListingFilterResult({
    this.status,
    this.sort,
    this.query,
    this.date,
    this.startDate,
    this.endDate,
    this.reset = false,
  });

  /// True when the user tapped Reset. Callers must restore *all* defaults,
  /// including state that lives outside the sheet (search fields, global
  /// specialty filter, ...), instead of treating null as "keep current".
  final bool reset;
  final TStatus? status;
  final TSort? sort;
  final String? query;
  final DateTime? date;
  final DateTime? startDate;
  final DateTime? endDate;

  bool get isEmpty =>
      status == null &&
      sort == null &&
      (query == null || query!.trim().isEmpty) &&
      date == null &&
      startDate == null &&
      endDate == null;

  bool get isNotEmpty => !isEmpty;
}

/// Opens a bottom-sheet drawer for sorting and filtering records across
/// feasible statuses, date ranges, keywords, and sort orders.
Future<ListingFilterResult<TStatus, TSort>?> showAppListingFilterSheet<TStatus, TSort>({
  required BuildContext context,
  String title = 'Filter & Sort',
  String? subtitle,
  List<FilterOption<TStatus>>? statusOptions,
  TStatus? initialStatus,
  String statusLabel = 'Status',
  List<FilterOption<TSort>>? sortOptions,
  TSort? initialSort,
  String sortLabel = 'Sort by',
  bool showSearch = false,
  String searchHint = 'Search...',
  String? initialQuery,
  bool showSingleDate = false,
  String dateLabel = 'Date',
  DateTime? initialDate,
  bool showDateRange = false,
  String dateRangeLabel = 'Date Range',
  DateTime? initialStartDate,
  DateTime? initialEndDate,
  WidgetBuilder? extraBuilder,
}) {
  return showAppSheet<ListingFilterResult<TStatus, TSort>>(
    context: context,
    title: title,
    subtitle: subtitle,
    body: (sheetContext) => _ListingFilterBody<TStatus, TSort>(
      sheetContext: sheetContext,
      statusOptions: statusOptions,
      initialStatus: initialStatus,
      statusLabel: statusLabel,
      sortOptions: sortOptions,
      initialSort: initialSort,
      sortLabel: sortLabel,
      showSearch: showSearch,
      searchHint: searchHint,
      initialQuery: initialQuery,
      showSingleDate: showSingleDate,
      dateLabel: dateLabel,
      initialDate: initialDate,
      showDateRange: showDateRange,
      dateRangeLabel: dateRangeLabel,
      initialStartDate: initialStartDate,
      initialEndDate: initialEndDate,
      extraBuilder: extraBuilder,
    ),
  );
}

class _ListingFilterBody<TStatus, TSort> extends StatefulWidget {
  const _ListingFilterBody({
    required this.sheetContext,
    this.statusOptions,
    this.initialStatus,
    required this.statusLabel,
    this.sortOptions,
    this.initialSort,
    required this.sortLabel,
    required this.showSearch,
    required this.searchHint,
    this.initialQuery,
    required this.showSingleDate,
    required this.dateLabel,
    this.initialDate,
    required this.showDateRange,
    required this.dateRangeLabel,
    this.initialStartDate,
    this.initialEndDate,
    this.extraBuilder,
  });

  final BuildContext sheetContext;
  final List<FilterOption<TStatus>>? statusOptions;
  final TStatus? initialStatus;
  final String statusLabel;
  final List<FilterOption<TSort>>? sortOptions;
  final TSort? initialSort;
  final String sortLabel;
  final bool showSearch;
  final String searchHint;
  final String? initialQuery;
  final bool showSingleDate;
  final String dateLabel;
  final DateTime? initialDate;
  final bool showDateRange;
  final String dateRangeLabel;
  final DateTime? initialStartDate;
  final DateTime? initialEndDate;
  final WidgetBuilder? extraBuilder;

  @override
  State<_ListingFilterBody<TStatus, TSort>> createState() =>
      _ListingFilterBodyState<TStatus, TSort>();
}

class _ListingFilterBodyState<TStatus, TSort>
    extends State<_ListingFilterBody<TStatus, TSort>> {
  late TStatus? _status = widget.initialStatus;
  late TSort? _sort = widget.initialSort;
  late final TextEditingController _queryController =
      TextEditingController(text: widget.initialQuery ?? '');
  late DateTime? _date = widget.initialDate;
  late DateTime? _startDate = widget.initialStartDate;
  late DateTime? _endDate = widget.initialEndDate;

  @override
  void dispose() {
    _queryController.dispose();
    super.dispose();
  }

  void _reset() {
    // Reset must reach the caller. Dismissing the sheet after a local-only
    // reset used to return null, leaving the previous filters in place.
    Navigator.of(widget.sheetContext).pop(
      ListingFilterResult<TStatus, TSort>(reset: true),
    );
  }

  void _apply() {
    final result = ListingFilterResult<TStatus, TSort>(
      status: _status,
      sort: _sort,
      query: _queryController.text.trim().isEmpty
          ? null
          : _queryController.text.trim(),
      date: _date,
      startDate: _startDate,
      endDate: _endDate,
    );
    Navigator.of(widget.sheetContext).pop(result);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.showSearch) ...[
          AppTextField(
            hint: widget.searchHint,
            controller: _queryController,
            prefix: Icon(LucideIcons.search, size: 18, color: c.textMuted),
            textInputAction: TextInputAction.done,
          ),
          const SizedBox(height: Space.lg),
        ],

        if (widget.statusOptions != null &&
            widget.statusOptions!.isNotEmpty) ...[
          AppText(
            widget.statusLabel,
            variant: TypeVariant.small,
            weight: AppFontWeight.bold,
            color: c.textMuted,
          ),
          const SizedBox(height: Space.sm),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: widget.statusOptions!.map((opt) {
              final isSelected = _status == opt.value;
              return _ChipPill(
                label: opt.label,
                icon: opt.icon,
                selected: isSelected,
                onTap: () {
                  setState(() {
                    _status = isSelected ? null : opt.value;
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: Space.lg),
        ],

        if (widget.showSingleDate) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              AppText(
                widget.dateLabel,
                variant: TypeVariant.small,
                weight: AppFontWeight.bold,
                color: c.textMuted,
              ),
              if (_date != null)
                GestureDetector(
                  onTap: () => setState(() => _date = null),
                  child: AppText(
                    'Clear',
                    variant: TypeVariant.small,
                    weight: AppFontWeight.semibold,
                    color: c.feedback('danger600'),
                  ),
                ),
            ],
          ),
          const SizedBox(height: Space.sm),
          AppDateField(
            value: _date,
            placeholder: 'Select Date',
            firstDate: DateTime(2020),
            lastDate: DateTime(DateTime.now().year + 2),
            onChanged: (d) => setState(() => _date = d),
          ),
          const SizedBox(height: Space.lg),
        ],

        if (widget.showDateRange) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              AppText(
                widget.dateRangeLabel,
                variant: TypeVariant.small,
                weight: AppFontWeight.bold,
                color: c.textMuted,
              ),
              if (_startDate != null || _endDate != null)
                GestureDetector(
                  onTap: () => setState(() {
                    _startDate = null;
                    _endDate = null;
                  }),
                  child: AppText(
                    'Clear',
                    variant: TypeVariant.small,
                    weight: AppFontWeight.semibold,
                    color: c.feedback('danger600'),
                  ),
                ),
            ],
          ),
          const SizedBox(height: Space.sm),
          // From → To is a chronological English range; keep it in that visual
          // order even while the surrounding UI is Urdu RTL.
          Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              children: [
              Expanded(
                child: AppDateField(
                  label: 'From',
                  value: _startDate,
                  placeholder: 'Start',
                  firstDate: DateTime(2020),
                  lastDate: DateTime(DateTime.now().year + 2),
                  onChanged: (d) => setState(() {
                    _startDate = d;
                    if (_endDate != null && _endDate!.isBefore(d)) {
                      _endDate = d;
                    }
                  }),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: AppDateField(
                  label: 'To',
                  value: _endDate,
                  placeholder: 'End',
                  firstDate: _startDate ?? DateTime(2020),
                  lastDate: DateTime(DateTime.now().year + 2),
                  onChanged: (d) => setState(() => _endDate = d),
                ),
              ),
              ],
            ),
          ),
          const SizedBox(height: Space.lg),
        ],

        if (widget.sortOptions != null && widget.sortOptions!.isNotEmpty) ...[
          AppText(
            widget.sortLabel,
            variant: TypeVariant.small,
            weight: AppFontWeight.bold,
            color: c.textMuted,
          ),
          const SizedBox(height: Space.sm),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: widget.sortOptions!.map((opt) {
              final isSelected = _sort == opt.value;
              return _ChipPill(
                label: opt.label,
                icon: opt.icon,
                selected: isSelected,
                onTap: () {
                  setState(() {
                    _sort = isSelected ? null : opt.value;
                  });
                },
              );
            }).toList(),
          ),
          const SizedBox(height: Space.lg),
        ],

        if (widget.extraBuilder != null) ...[
          widget.extraBuilder!(context),
          const SizedBox(height: Space.lg),
        ],

        Row(
          children: [
            Expanded(
              child: AppButton(
                label: 'Reset',
                variant: ButtonVariant.secondary,
                onPressed: _reset,
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: AppButton(
                label: 'Apply Filters',
                variant: ButtonVariant.primary,
                onPressed: _apply,
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _ChipPill extends StatelessWidget {
  const _ChipPill({
    required this.label,
    this.icon,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final bg = selected ? c.brand(50) : c.surfaceMuted;
    final border = selected ? c.brand(500) : c.border;
    final text = selected ? c.brand(700) : c.text;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.pill),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.md,
            vertical: Space.xs + 2,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(Radii.pill),
            border: Border.all(color: border, width: selected ? 1.5 : 1),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: text),
                const SizedBox(width: Space.xs),
              ],
              AppText(
                label,
                variant: TypeVariant.small,
                weight: selected ? AppFontWeight.bold : AppFontWeight.medium,
                color: text,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
