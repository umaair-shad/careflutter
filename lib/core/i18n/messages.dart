import 'dart:convert';
import 'package:flutter/services.dart' show rootBundle, AssetBundle;

/// Translation namespaces, one JSON asset per locale (copied verbatim from the
/// RN app). Each becomes a top-level key in the message tree.
const List<String> kMessageNamespaces = [
  'common',
  'labels',
  'shared',
  'apiErrors',
  'customerA',
  'customerB',
  'caregiverA',
  'caregiverB',
  'mobile',
  'mobileCustomer',
  'mobileCaregiver',
  // P4 retrofit namespaces (chat, calling, misc, and the remaining
  // customer/caregiver screens) — one per work area.
  'p4Chat',
  'p4Call',
  'p4Misc',
  'p4Customer',
  'p4CustomerB',
  'p4Caregiver',
  'p4CaregiverB',
  'p4Auth',
  'p4Contacts',
  'p4Legal',
  'p4CgProfile',
  'p4CgAvail',
  'p4CgReq',
  'p4Pay',
  'p4Lists',
  'p4CgEarn',
  'p4CgVisit',
  'p4Prefs',
];

const List<String> kSupportedLocales = ['en', 'ur'];

typedef MessageTree = Map<String, dynamic>;

/// Deep-merges [over] onto [base]; nested maps merge, scalars from [over] win.
/// Used so Urdu falls back to English for any untranslated key.
MessageTree deepMerge(MessageTree base, MessageTree over) {
  final out = MessageTree.from(base);
  over.forEach((k, v) {
    final b = out[k];
    if (v is Map && b is Map) {
      out[k] = deepMerge(
          Map<String, dynamic>.from(b), Map<String, dynamic>.from(v));
    } else {
      out[k] = v;
    }
  });
  return out;
}

/// Loads one locale's namespace files into `{ namespace: {...} }`.
Future<MessageTree> _loadLocale(String locale, AssetBundle bundle) async {
  final tree = <String, dynamic>{};
  for (final ns in kMessageNamespaces) {
    final raw = await bundle.loadString('assets/i18n/$locale/$ns.json');
    tree[ns] = json.decode(raw);
  }
  return tree;
}

/// Loads `en` and `ur`, with `ur` deep-merged over `en` for fallback.
/// Returns `{ 'en': tree, 'ur': tree }`.
Future<Map<String, MessageTree>> loadMessages([AssetBundle? bundle]) async {
  final b = bundle ?? rootBundle;
  final en = await _loadLocale('en', b);
  final urOnly = await _loadLocale('ur', b);
  return {'en': en, 'ur': deepMerge(en, urOnly)};
}
