import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/i18n/messages_provider.dart';
import '../../../core/i18n/translate.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_button.dart';
import '../../../shared/widgets/app_fields.dart';
import '../../../shared/widgets/app_screen.dart';
import '../../../shared/widgets/app_text.dart';
import '../../../shared/widgets/app_text_field.dart';
import '../../../shared/widgets/premium.dart';
import '../../../shared/widgets/states.dart';
import '../../../shared/widgets/toast.dart';
import '../data/customer_providers.dart';
import '../domain/emergency_contact.dart';

/// The customer's SOS emergency contacts — people who can be alerted during an
/// emergency. Lists saved contacts, supports add (bottom sheet) and delete
/// (confirm dialog). Route: `/customer/contacts`.
///
/// The backend persists only `{ name, phone }`; a chosen relationship is folded
/// into the name (its own example is `"Hamza Khan (spouse)"`).
class EmergencyContactsScreen extends ConsumerWidget {
  const EmergencyContactsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    final async = ref.watch(customerEmergencyContactsProvider);

    return AppScreen(
      title: t('p4Contacts.title'),
      showBack: true,
      scroll: false,
      trailing: IconButton(
        tooltip: t('p4Contacts.addTooltip'),
        onPressed: () => _openAddSheet(context, ref, t),
        icon: Icon(LucideIcons.userPlus, color: c.brand(700)),
      ),
      child: async.when(
        loading: () => ListView(
          children: List.generate(
            4,
            (_) => const Padding(
              padding: EdgeInsets.only(bottom: Space.md),
              child: Skeleton(height: 88),
            ),
          ),
        ),
        error: (e, _) => ErrorView(
          error: e,
          onRetry: () => ref.invalidate(customerEmergencyContactsProvider),
        ),
        data: (contacts) {
          if (contacts.isEmpty) {
            return Center(
              child: Entrance(
                child: EmptyView(
                  icon: LucideIcons.shieldAlert,
                  title: t('p4Contacts.emptyTitle'),
                  text: t('p4Contacts.emptyText'),
                  action: AppButton(
                    label: t('p4Contacts.add'),
                    icon: LucideIcons.plus,
                    onPressed: () => _openAddSheet(context, ref, t),
                  ),
                ),
              ),
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Entrance(child: _NoteBanner(t: t)),
              const SizedBox(height: Space.md),
              Expanded(
                child: RefreshIndicator(
                  color: c.brand(700),
                  onRefresh: () async =>
                      ref.invalidate(customerEmergencyContactsProvider),
                  child: ListView.separated(
                    padding: const EdgeInsets.only(bottom: Space.sm),
                    itemCount: contacts.length,
                    separatorBuilder: (_, _) => const SizedBox(height: Space.md),
                    itemBuilder: (_, i) => Entrance(
                      delay: Duration(milliseconds: 40 * i),
                      child: _ContactCard(
                        contact: contacts[i],
                        t: t,
                        onDelete: () =>
                            _confirmDelete(context, ref, t, contacts[i]),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: Space.md),
              AppButton(
                label: t('p4Contacts.add'),
                icon: LucideIcons.plus,
                block: true,
                onPressed: () => _openAddSheet(context, ref, t),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _openAddSheet(
      BuildContext context, WidgetRef ref, Translate t) async {
    final c = context.care;
    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.xl)),
      ),
      builder: (_) => const _AddContactSheet(),
    );
    if (added == true && context.mounted) {
      ref.invalidate(customerEmergencyContactsProvider);
      AppToast.show(context, t('p4Contacts.added'));
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    WidgetRef ref,
    Translate t,
    EmergencyContact contact,
  ) async {
    final c = context.care;
    final name = contact.name.trim().isEmpty ? '—' : contact.name.trim();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: c.surface,
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(Radii.lg)),
        title: AppText(t('p4Contacts.deleteTitle'),
            variant: TypeVariant.title, weight: AppFontWeight.bold),
        content: AppText(
          t('p4Contacts.deleteMessage', {'name': name}),
          color: c.textMuted,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: AppText(t('p4Contacts.cancel'),
                weight: AppFontWeight.semibold, color: c.textMuted),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: AppText(t('p4Contacts.remove'),
                weight: AppFontWeight.bold, color: c.feedback('danger700')),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(customerApiProvider).removeEmergencyContact(contact.id);
      if (!context.mounted) return;
      ref.invalidate(customerEmergencyContactsProvider);
      AppToast.show(context, t('p4Contacts.removed'));
    } catch (e) {
      if (context.mounted) {
        AppToast.show(context, _errorText(e), error: true);
      }
    }
  }
}

/// A warm note explaining who gets alerted during an SOS.
class _NoteBanner extends StatelessWidget {
  const _NoteBanner({required this.t});
  final Translate t;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    return Container(
      padding: const EdgeInsets.all(Space.md),
      decoration: BoxDecoration(
        color: c.feedback('warning50'),
        borderRadius: BorderRadius.circular(Radii.lg),
        border: Border.all(color: c.feedback('warning200')),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(LucideIcons.shieldAlert,
              size: 20, color: c.feedback('warning700')),
          const SizedBox(width: Space.sm),
          Expanded(
            child: AppText(
              t('p4Contacts.note'),
              variant: TypeVariant.small,
              weight: AppFontWeight.semibold,
              color: c.feedback('warning700'),
            ),
          ),
        ],
      ),
    );
  }
}

class _ContactCard extends StatelessWidget {
  const _ContactCard({
    required this.contact,
    required this.t,
    required this.onDelete,
  });
  final EmergencyContact contact;
  final Translate t;
  final VoidCallback onDelete;

  String get _initials {
    final trimmed = contact.name.trim();
    if (trimmed.isEmpty) return '?';
    return trimmed
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0])
        .join()
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final name = contact.name.trim().isEmpty ? '—' : contact.name.trim();
    final relationship = contact.relationship?.trim();
    return PremiumCard(
      padding: const EdgeInsets.all(Space.md),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [c.accent(400), c.accent(600)],
              ),
              borderRadius: BorderRadius.circular(Radii.md),
              boxShadow: [
                BoxShadow(
                  color: c.accent(500).withValues(alpha: 0.35),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: AppText(_initials,
                weight: AppFontWeight.extrabold,
                color: const Color(0xFFFFFFFF)),
          ),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                AppText(name, weight: AppFontWeight.bold, maxLines: 1),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Icon(LucideIcons.phone, size: 13, color: c.textMuted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: AppText(
                        contact.phone.trim().isEmpty ? '—' : contact.phone.trim(),
                        variant: TypeVariant.small,
                        color: c.textMuted,
                        numeric: true,
                        maxLines: 1,
                      ),
                    ),
                  ],
                ),
                if (relationship != null && relationship.isNotEmpty) ...[
                  const SizedBox(height: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: Space.sm, vertical: 2),
                    decoration: BoxDecoration(
                      color: c.brand(50),
                      borderRadius: BorderRadius.circular(Radii.sm),
                    ),
                    child: AppText(relationship,
                        variant: TypeVariant.caption,
                        weight: AppFontWeight.semibold,
                        color: c.brand(700)),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: Space.xs),
          IconButton(
            tooltip: t('p4Contacts.deleteTooltip'),
            onPressed: onDelete,
            icon: Icon(LucideIcons.trash2, size: 20, color: c.feedback('danger600')),
          ),
        ],
      ),
    );
  }
}

/// Bottom-sheet form to add an emergency contact. Calls the API directly and
/// pops `true` on success so the caller can refresh + toast.
class _AddContactSheet extends ConsumerStatefulWidget {
  const _AddContactSheet();

  @override
  ConsumerState<_AddContactSheet> createState() => _AddContactSheetState();
}

class _AddContactSheetState extends ConsumerState<_AddContactSheet> {
  final _name = TextEditingController();
  final _phone = TextEditingController();
  String? _relationship; // relationship key (e.g. 'spouse'), or null.
  String? _nameError;
  String? _phoneError;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  List<({String value, String label})> _relationshipOptions(Translate t) => [
        (value: 'spouse', label: t('p4Contacts.relSpouse')),
        (value: 'parent', label: t('p4Contacts.relParent')),
        (value: 'child', label: t('p4Contacts.relChild')),
        (value: 'sibling', label: t('p4Contacts.relSibling')),
        (value: 'relative', label: t('p4Contacts.relRelative')),
        (value: 'friend', label: t('p4Contacts.relFriend')),
        (value: 'neighbour', label: t('p4Contacts.relNeighbour')),
        (value: 'other', label: t('p4Contacts.relOther')),
      ];

  Future<void> _save(Translate t) async {
    final name = _name.text.trim();
    final phone = _phone.text.trim();
    setState(() {
      _nameError = name.isEmpty ? t('p4Contacts.nameRequired') : null;
      _phoneError = phone.isEmpty ? t('p4Contacts.phoneRequired') : null;
    });
    if (name.isEmpty || phone.isEmpty) return;

    // Fold the relationship into the name, mirroring the backend's convention
    // ("Hamza Khan (spouse)"), since it stores only { name, phone }.
    final label = _relationship == null
        ? null
        : _relationshipOptions(t)
            .firstWhere((o) => o.value == _relationship)
            .label;
    final composedName = label == null ? name : '$name ($label)';

    setState(() => _saving = true);
    try {
      await ref
          .read(customerApiProvider)
          .addEmergencyContact(name: composedName, phone: phone);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _saving = false);
        AppToast.show(context, _errorText(e), error: true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final t = ref.watch(translateProvider);
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: Space.lg,
          right: Space.lg,
          top: Space.md,
          bottom: Space.lg + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: c.borderStrong,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: Space.lg),
            Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: c.accent(100),
                    borderRadius: BorderRadius.circular(Radii.md),
                  ),
                  child: Icon(LucideIcons.shieldPlus,
                      size: 20, color: c.accent(700)),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppText(t('p4Contacts.sheetTitle'),
                          variant: TypeVariant.title,
                          weight: AppFontWeight.bold,
                          maxLines: 1),
                      AppText(t('p4Contacts.sheetSubtitle'),
                          variant: TypeVariant.small,
                          color: c.textMuted,
                          maxLines: 2),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.lg),
            AppTextField(
              label: t('p4Contacts.nameLabel'),
              hint: t('p4Contacts.nameHint'),
              controller: _name,
              textInputAction: TextInputAction.next,
              autofocus: true,
              errorText: _nameError,
              onChanged: (_) {
                if (_nameError != null) setState(() => _nameError = null);
              },
            ),
            const SizedBox(height: Space.md),
            AppTextField(
              label: t('p4Contacts.phoneLabel'),
              hint: t('p4Contacts.phoneHint'),
              controller: _phone,
              keyboardType: TextInputType.phone,
              textInputAction: TextInputAction.done,
              errorText: _phoneError,
              onChanged: (_) {
                if (_phoneError != null) setState(() => _phoneError = null);
              },
            ),
            const SizedBox(height: Space.md),
            AppSelectField<String>(
              label: t('p4Contacts.relationshipLabel'),
              title: t('p4Contacts.relationshipTitle'),
              placeholder: t('p4Contacts.relationshipPlaceholder'),
              icon: LucideIcons.users,
              value: _relationship,
              options: _relationshipOptions(t),
              onChanged: (v) => setState(() => _relationship = v),
            ),
            const SizedBox(height: Space.xl),
            AppButton(
              label: t('p4Contacts.save'),
              icon: LucideIcons.check,
              block: true,
              loading: _saving,
              onPressed: _saving ? null : () => _save(t),
            ),
            const SizedBox(height: Space.sm),
            AppButton(
              label: t('p4Contacts.cancel'),
              variant: ButtonVariant.ghost,
              block: true,
              onPressed:
                  _saving ? null : () => Navigator.of(context).pop(false),
            ),
          ],
        ),
      ),
    );
  }
}

/// Best-effort message from a thrown error (an [ApiError] exposes `.message`).
String _errorText(Object e) {
  final dynamic err = e;
  try {
    final msg = err.message;
    if (msg is String && msg.isNotEmpty) return msg;
  } catch (_) {}
  return e.toString();
}
