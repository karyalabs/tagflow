import 'package:meta/meta.dart';
import 'package:tagflow/src/model/blocks.dart';
import 'package:tagflow/src/model/document.dart';
import 'package:tagflow/src/model/span.dart';

/// Rules for content that comes from outside the app: which URLs links and
/// images may use, which embeds may appear and how large a document may be.
///
/// Every adapter applies a policy, and decoded JSON should pass through
/// [apply] before it renders. The defaults allow `http`, `https` and
/// `mailto` links, remote images but no `data:` images, every embed type,
/// and drop what they reject rather than keeping a placeholder.
@immutable
final class ContentPolicy {
  /// Creates a policy. The defaults suit untrusted content.
  const ContentPolicy({
    this.allowedSchemes = const {'http', 'https', 'mailto'},
    this.allowRemoteImages = true,
    this.allowDataImages = false,
    this.allowRelativeImages = false,
    this.allowedEmbedTypes,
    this.keepPlaceholders = false,
    this.baseUrl,
    this.maxDepth = 64,
    this.maxBlocks = 50000,
  }) : assert(maxDepth > 0, 'maxDepth must be positive'),
       assert(maxBlocks > 0, 'maxBlocks must be positive');

  /// The URL schemes links and images may use, in lower case.
  ///
  /// Add the schemes of links that should survive, such as `tel` or `obsidian`
  /// in a person's own notes. A `data:` link is rejected all the same, and a
  /// `data:` image goes by [allowDataImages].
  final Set<String> allowedSchemes;

  /// Whether images may load over `http` or `https`.
  final bool allowRemoteImages;

  /// Whether images may use `data:image/...` URLs.
  final bool allowDataImages;

  /// Whether images may keep a relative URL, such as `attachments/photo.png`,
  /// when there is no [baseUrl] to resolve it against.
  ///
  /// Turn it on in an app that opens the person's own files and finds their
  /// images itself, so that reading and saving a file keeps them. The app gets
  /// the URL as it is written, which can be `../../photo.png` or
  /// `/etc/photo.png`, so it decides which folders it reads from. A URL that
  /// names a host, such as `//example.com/photo.png`, is still rejected.
  final bool allowRelativeImages;

  /// The embed types allowed, or null to allow every type.
  ///
  /// [EmbedBlock.unsupported] placeholders are governed by
  /// [keepPlaceholders] instead, and keep a `url` only when it is allowed as
  /// a [link].
  final Set<String>? allowedEmbedTypes;

  /// Whether rejected content becomes an [EmbedBlock.unsupported]
  /// placeholder instead of disappearing.
  final bool keepPlaceholders;

  /// The URL relative links and images resolve against. Without it, relative
  /// links are kept as they are, and relative images are dropped unless
  /// [allowRelativeImages] is on.
  final Uri? baseUrl;

  /// How deeply blocks may nest. Deeper blocks are dropped.
  final int maxDepth;

  /// How many blocks a document may hold. Blocks past the limit are dropped.
  final int maxBlocks;

  /// Returns the URL a link to [raw] should open, or null to drop the link
  /// and keep its text.
  Uri? link(String raw) {
    final uri = _parse(raw);
    if (uri == null) return null;
    if (!uri.hasScheme) {
      if (uri.hasAuthority) return null;
      final base = baseUrl;
      return base == null ? uri : _link(_stored(base.resolveUri(uri)));
    }
    return _link(uri);
  }

  Uri? _link(Uri? uri) {
    if (uri == null) return null;
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'data') return null;
    return allowedSchemes.contains(scheme) ? uri : null;
  }

  /// Returns the URL an image at [raw] should load from, or null to reject
  /// the image.
  Uri? image(String raw) {
    var uri = _parse(raw);
    if (uri == null) return null;
    if (!uri.hasScheme) {
      final base = baseUrl;
      if (uri.hasAuthority) return null;
      if (base == null) return allowRelativeImages ? uri : null;
      uri = _stored(base.resolveUri(uri));
      if (uri == null) return null;
    }
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'data') {
      return allowDataImages && raw.trim().startsWith('data:image/')
          ? uri
          : null;
    }
    if ((scheme == 'http' || scheme == 'https') && !allowRemoteImages) {
      return null;
    }
    return allowedSchemes.contains(scheme) ? uri : null;
  }

  /// Whether an embed of [type] may appear.
  bool allowsEmbed(String type) =>
      type == EmbedBlock.unsupported ? keepPlaceholders : _allowsType(type);

  bool _allowsType(String type) => allowedEmbedTypes?.contains(type) ?? true;

  /// A placeholder for rejected content, or null when this policy drops it.
  ///
  /// [source] names what was rejected, such as `video` or `image`.
  EmbedBlock? placeholder({required String id, required String source}) =>
      keepPlaceholders
      ? EmbedBlock(
          id: id,
          type: EmbedBlock.unsupported,
          attributes: {'source': source},
        )
      : null;

  /// Returns [document] with everything this policy rejects removed or
  /// replaced by placeholders. Its revision is unchanged.
  TagflowDocument apply(TagflowDocument document) => TagflowDocument(
    blocks: _Sanitizer(this).blocks(document.blocks, 1),
    revision: document.revision,
  );
}

/// The [attributes] an embed of [type] may keep under [policy].
///
/// The `url` of an [EmbedBlock.unsupported] placeholder is a link that a
/// renderer offers to open, so one that [policy] rejects is removed. What the
/// attributes of other embeds mean is up to the app that renders them.
@internal
Map<String, Object?> checkedAttributes(
  ContentPolicy policy,
  String type,
  Map<String, Object?> attributes,
) {
  if (type != EmbedBlock.unsupported || !attributes.containsKey('url')) {
    return attributes;
  }
  final url = attributes['url'];
  final link = url is String ? policy.link(url) : null;
  return {
    for (final MapEntry(:key, :value) in attributes.entries)
      if (key != 'url') key: value else if (link != null) key: '$link',
  };
}

final class _Sanitizer {
  _Sanitizer(this.policy) : budget = policy.maxBlocks;

  final ContentPolicy policy;
  int budget;

  List<Block> blocks(List<Block> blocks, int depth) {
    final kept = <Block>[];
    for (final block in blocks) {
      if (budget == 0) break;
      if (depth > policy.maxDepth) {
        final stub = policy.placeholder(id: block.id, source: 'depth');
        if (stub != null) {
          kept.add(stub);
          budget--;
        }
        continue;
      }
      budget--;
      final clean = this.block(block, depth);
      if (clean != null) kept.add(clean);
    }
    return kept;
  }

  List<Span> spans(List<Span> spans) => [
    for (final span in spans)
      if (span.link case final target?)
        Span(span.text, marks: span.marks, link: link(target))
      else
        span,
  ];

  Uri? link(Uri? target) => target == null ? null : policy.link('$target');

  Block? block(Block block, int depth) {
    List<Block> inner(List<Block> children) => blocks(children, depth + 1);
    return switch (block) {
      ParagraphBlock(:final id) => ParagraphBlock(
        id: id,
        spans: spans(block.spans),
      ),
      HeadingBlock(:final id, :final level) => HeadingBlock(
        id: id,
        level: level,
        spans: spans(block.spans),
      ),
      // A placeholder for an item that is too deep can't be in a list.
      ListBlock() => block.withChildren([
        ...inner(block.items).whereType<ListItem>(),
      ]),
      ListItem() => block.withChildren(inner(block.children)),
      QuoteBlock() => block.withChildren(inner(block.children)),
      CalloutBlock(:final id, :final tone) => CalloutBlock(
        id: id,
        tone: tone,
        title: spans(block.title),
        children: inner(block.children),
      ),
      DisclosureBlock(:final id, :final initiallyExpanded) => DisclosureBlock(
        id: id,
        summary: spans(block.summary),
        initiallyExpanded: initiallyExpanded,
        children: inner(block.children),
      ),
      CodeBlock() || MathBlock() || DividerBlock() => block,
      ImageBlock(:final id, :final url, :final alt) => switch (policy.image(
        '$url',
      )) {
        null => policy.placeholder(id: id, source: 'image'),
        final allowed => ImageBlock(
          id: id,
          url: allowed,
          alt: alt,
          link: link(block.link),
          width: block.width,
          height: block.height,
        ),
      },
      TableBlock(:final id, :final columns, :final headerRows) => TableBlock(
        id: id,
        columns: columns,
        headerRows: headerRows,
        rows: [
          for (final row in block.rows)
            [for (final cell in row) TableCell(children: inner(cell.children))],
        ],
      ),
      EmbedBlock(:final id, :final type) =>
        policy.allowsEmbed(type)
            ? EmbedBlock(
                id: id,
                type: type,
                attributes: checkedAttributes(policy, type, block.attributes),
                children: inner(block.children),
              )
            : policy.placeholder(id: id, source: type),
    };
  }
}

Uri? _parse(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  final uri = Uri.tryParse(trimmed);
  return uri == null ? null : _stored(uri);
}

/// [uri] as it reads once it is written down, or null when it does not.
///
/// [Uri] normalizes each part but not what that makes of the whole. It turns
/// `/.//example.com` into `//example.com`, a path that names a host as soon as
/// anyone opens it.
Uri? _stored(Uri uri) {
  var text = '$uri';
  // One round settles all but the strangest URLs.
  for (var i = 0; i < 4; i++) {
    final read = Uri.tryParse(text);
    if (read == null) return null;
    if ('$read' == text) return read;
    text = '$read';
  }
  return null;
}
