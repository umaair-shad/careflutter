import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/spacing.dart';
import '../../../core/theme/typography.dart';
import '../../../shared/widgets/app_text.dart';

/// Native Flutter renderer for TipTap HTML returned by `GET /editorial/pages/:slug`.
/// Renders headings (`h1`/`h2`/`h3`), paragraphs (`p`), bullet lists (`ul`/`li`),
/// inline bold (`strong`/`b`), and clickable links (`a`) using CareSaath typography
/// in both light and dark themes.
class EditorialHtmlView extends StatelessWidget {
  const EditorialHtmlView({super.key, required this.html});

  final String html;

  @override
  Widget build(BuildContext context) {
    final blocks = _parseBlocks(html);
    final c = context.care;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < blocks.length; i++) ...[
          if (blocks[i].type == _BlockType.h2 && i > 0) ...[
            const SizedBox(height: Space.xl),
            Divider(height: 1, thickness: 1, color: c.border),
            const SizedBox(height: Space.xl),
          ] else if (i > 0) ...[
            SizedBox(
              height: blocks[i].type == _BlockType.h3 ? Space.lg : Space.md,
            ),
          ],
          _buildBlock(context, blocks[i]),
        ],
      ],
    );
  }

  Widget _buildBlock(BuildContext context, _HtmlBlock block) {
    final c = context.care;
    switch (block.type) {
      case _BlockType.h1:
      case _BlockType.h2:
        return AppText(
          _decodeEntities(_stripTags(block.raw)),
          variant: TypeVariant.lead,
          weight: AppFontWeight.extrabold,
          color: c.text,
        );
      case _BlockType.h3:
        return AppText(
          _decodeEntities(_stripTags(block.raw)),
          variant: TypeVariant.title,
          weight: AppFontWeight.bold,
          color: c.text,
        );
      case _BlockType.paragraph:
        return _RichInlineText(rawHtml: block.raw);
      case _BlockType.list:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < block.items.length; i++)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : Space.sm + 2),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      margin: const EdgeInsets.only(top: 9, right: Space.md),
                      decoration: BoxDecoration(
                        color: c.primaryText,
                        shape: BoxShape.circle,
                      ),
                    ),
                    Expanded(child: _RichInlineText(rawHtml: block.items[i])),
                  ],
                ),
              ),
          ],
        );
    }
  }
}

class _RichInlineText extends StatelessWidget {
  const _RichInlineText({required this.rawHtml});

  final String rawHtml;

  @override
  Widget build(BuildContext context) {
    final c = context.care;
    final baseStyle = Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: c.text,
          height: 1.6,
          fontSize: 15,
        ) ??
        TextStyle(color: c.text, height: 1.6, fontSize: 15);

    final spans = _buildInlineSpans(rawHtml, baseStyle, c.primaryText);
    return Text.rich(TextSpan(style: baseStyle, children: spans));
  }
}

List<InlineSpan> _buildInlineSpans(
  String html,
  TextStyle baseStyle,
  Color linkColor,
) {
  final spans = <InlineSpan>[];
  final tokenRegex = RegExp(
    r'<(strong|b)>(.*?)</\1>|<a[^>]*href="([^"]*)"[^>]*>(.*?)</a>',
    caseSensitive: false,
    dotAll: true,
  );

  var lastIndex = 0;
  for (final match in tokenRegex.allMatches(html)) {
    if (match.start > lastIndex) {
      final plain = _decodeEntities(_stripTags(html.substring(lastIndex, match.start)));
      if (plain.isNotEmpty) {
        spans.add(TextSpan(text: plain));
      }
    }

    if (match.group(1) != null) {
      final boldText = _decodeEntities(_stripTags(match.group(2) ?? ''));
      spans.add(
        TextSpan(
          text: boldText,
          style: baseStyle.copyWith(fontWeight: FontWeight.w700),
        ),
      );
    } else if (match.group(3) != null) {
      final href = match.group(3) ?? '';
      final label = _decodeEntities(_stripTags(match.group(4) ?? href));
      spans.add(
        TextSpan(
          text: label,
          style: baseStyle.copyWith(
            color: linkColor,
            fontWeight: FontWeight.w600,
            decoration: TextDecoration.underline,
            decorationColor: linkColor,
          ),
          recognizer: TapGestureRecognizer()
            ..onTap = () {
              final uri = Uri.tryParse(href);
              const allowed = {'http', 'https', 'mailto', 'tel'};
              if (uri != null && allowed.contains(uri.scheme.toLowerCase())) {
                launchUrl(uri, mode: LaunchMode.externalApplication);
              }
            },
        ),
      );
    }
    lastIndex = match.end;
  }

  if (lastIndex < html.length) {
    final trailing = _decodeEntities(_stripTags(html.substring(lastIndex)));
    if (trailing.isNotEmpty) {
      spans.add(TextSpan(text: trailing));
    }
  }

  return spans;
}

enum _BlockType { h1, h2, h3, paragraph, list }

class _HtmlBlock {
  const _HtmlBlock(this.type, this.raw, [this.items = const []]);
  final _BlockType type;
  final String raw;
  final List<String> items;
}

List<_HtmlBlock> _parseBlocks(String html) {
  final blocks = <_HtmlBlock>[];
  final blockRegex = RegExp(
    r'<(h1|h2|h3|p|ul|ol)[^>]*>(.*?)</\1>',
    caseSensitive: false,
    dotAll: true,
  );
  final liRegex = RegExp(r'<li[^>]*>(.*?)</li>', caseSensitive: false, dotAll: true);

  for (final match in blockRegex.allMatches(html)) {
    final tag = (match.group(1) ?? '').toLowerCase();
    final inner = (match.group(2) ?? '').trim();
    if (inner.isEmpty) continue;

    switch (tag) {
      case 'h1':
        blocks.add(_HtmlBlock(_BlockType.h1, inner));
      case 'h2':
        blocks.add(_HtmlBlock(_BlockType.h2, inner));
      case 'h3':
        blocks.add(_HtmlBlock(_BlockType.h3, inner));
      case 'p':
        blocks.add(_HtmlBlock(_BlockType.paragraph, inner));
      case 'ul':
      case 'ol':
        final items = liRegex
            .allMatches(inner)
            .map((m) => (m.group(1) ?? '').trim())
            .where((s) => s.isNotEmpty)
            .toList();
        if (items.isNotEmpty) {
          blocks.add(_HtmlBlock(_BlockType.list, inner, items));
        }
    }
  }

  if (blocks.isEmpty && html.trim().isNotEmpty) {
    blocks.add(_HtmlBlock(_BlockType.paragraph, html.trim()));
  }
  return blocks;
}

String _stripTags(String input) => input.replaceAll(RegExp(r'<[^>]*>'), '');

String _decodeEntities(String input) {
  return input
      .replaceAll('&amp;', '&')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&rsquo;', '’')
      .replaceAll('&lsquo;', '‘')
      .replaceAll('&rdquo;', '”')
      .replaceAll('&ldquo;', '“')
      .replaceAll('&mdash;', '—')
      .replaceAll('&ndash;', '–')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}
