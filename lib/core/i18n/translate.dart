import 'icu.dart';

/// Scoped translator, like next-intl's `useTranslations('customerA')`.
///
/// `t('shell.nav.home')` looks up `customerA.shell.nav.home`. Unknown keys
/// render as the full key so gaps are visible. `call` strips `<b>` tags; `raw`
/// keeps them (for rich text).
class Translate {
  Translate(this._tree, {this.namespace});

  final Map<String, dynamic> _tree;
  final String? namespace;

  String _full(String key) => namespace == null ? key : '$namespace.$key';

  String? _lookup(String path) {
    dynamic node = _tree;
    for (final part in path.split('.')) {
      if (node is! Map) return null;
      node = node[part];
    }
    return node is String ? node : null;
  }

  /// Translate, with `<b>` tags stripped.
  String call(String key, [Values values = const {}]) => stripTags(raw(key, values));

  /// Translate, keeping `<b>` tags for rich rendering.
  String raw(String key, [Values values = const {}]) {
    final src = _lookup(_full(key));
    return src == null ? _full(key) : formatIcu(src, values);
  }

  bool has(String key) => _lookup(_full(key)) != null;

  /// A translator scoped to a (sub)namespace under this one.
  Translate scope(String ns) =>
      Translate(_tree, namespace: namespace == null ? ns : '$namespace.$ns');
}
