/// Minimal ICU MessageFormat, ported from `carenative/src/i18n/icu.ts`.
///
///   {name}                                         argument
///   {n, plural, =0 {…} one {# x} other {# xs}}     plural (# = number)
///   {kind, select, A {…} other {…}}                select
///
/// Rich `<b>…</b>` tags are left in place for [splitRich].
library;

typedef Values = Map<String, Object?>;

/// Index of the brace that closes the one at [open].
int _matchBrace(String src, int open) {
  var depth = 0;
  for (var i = open; i < src.length; i++) {
    final ch = src[i];
    if (ch == '{') {
      depth++;
    } else if (ch == '}' && --depth == 0) {
      return i;
    }
  }
  return src.length - 1;
}

/// "one {…} other {…}" -> { one: "…", other: "…" }
Map<String, String> _parseOptions(String body) {
  final out = <String, String>{};
  var i = 0;
  while (i < body.length) {
    final open = body.indexOf('{', i);
    if (open < 0) break;
    final key = body.substring(i, open).trim();
    final close = _matchBrace(body, open);
    out[key] = body.substring(open + 1, close);
    i = close + 1;
  }
  return out;
}

String _pluralCategory(num n) => n == 1 ? 'one' : 'other';

String formatIcu(String src, [Values values = const {}, num? hash]) {
  final out = StringBuffer();
  var i = 0;
  while (i < src.length) {
    final ch = src[i];
    if (ch == '#' && hash != null) {
      out.write(hash.toString());
      i++;
      continue;
    }
    if (ch != '{') {
      out.write(ch);
      i++;
      continue;
    }
    final close = _matchBrace(src, i);
    final inner = src.substring(i + 1, close);
    final first = inner.indexOf(',');
    if (first < 0) {
      final v = values[inner.trim()];
      out.write(v == null ? '' : v.toString());
    } else {
      final name = inner.substring(0, first).trim();
      final rest = inner.substring(first + 1);
      final second = rest.indexOf(',');
      final kind = (second < 0 ? rest : rest.substring(0, second)).trim();
      final options = second < 0 ? <String, String>{} : _parseOptions(rest.substring(second + 1));
      final raw = values[name];
      if (kind == 'plural') {
        final n = raw is num ? raw : num.tryParse('${raw ?? 0}') ?? 0;
        final pick = options['=$n'] ?? options[_pluralCategory(n)] ?? options['other'] ?? '';
        out.write(formatIcu(pick, values, n));
      } else if (kind == 'select') {
        final pick = options['${raw}'] ?? options['other'] ?? '';
        out.write(formatIcu(pick, values, hash));
      } else {
        out.write(raw == null ? '' : raw.toString());
      }
    }
    i = close + 1;
  }
  return out.toString();
}

typedef RichPart = ({String text, bool bold});

final _boldRe = RegExp(r'<b>(.*?)</b>');
final _tagRe = RegExp(r'</?[a-z]+>');

/// "Code <b>123456</b> sent" -> plain and bold runs. Other tags are dropped.
List<RichPart> splitRich(String text) {
  final parts = <RichPart>[];
  var last = 0;
  for (final m in _boldRe.allMatches(text)) {
    if (m.start > last) {
      parts.add((text: text.substring(last, m.start), bold: false));
    }
    parts.add((text: m.group(1)!, bold: true));
    last = m.end;
  }
  if (last < text.length) parts.add((text: text.substring(last), bold: false));
  return parts
      .map((p) => (text: p.text.replaceAll(_tagRe, ''), bold: p.bold))
      .toList();
}

String stripTags(String text) => text.replaceAll(_tagRe, '');
