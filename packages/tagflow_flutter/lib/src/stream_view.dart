import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:tagflow/tagflow.dart'
    show
        CodeBlock,
        DocumentUpdate,
        ImageBlock,
        ListItem,
        MarkdownStream,
        TagflowDocument;
import 'package:tagflow_flutter/src/body.dart';
import 'package:tagflow_flutter/src/registry.dart';
import 'package:tagflow_flutter/src/theme.dart';
import 'package:tagflow_flutter/src/view.dart';
import 'package:tagflow_flutter/src/view_scope.dart';

/// Renders a document that changes over time, such as an AI answer from a
/// `MarkdownStream`, from its stream of [updates].
///
/// ```dart
/// final answer = MarkdownStream();
/// // ...
/// TagflowStreamView.markdown(answer, onLink: launchUrl)
/// ```
///
/// Each update rebuilds the view with the new document. Blocks keep their
/// ids across updates, so only changed blocks rebuild and finished blocks
/// keep their state. Blocks that an update adds fade in briefly, unless
/// the platform asks for reduced motion; blocks of [initial] show at once.
///
/// Pass a broadcast stream, as `MarkdownStream.updates` is, when the view can
/// leave the page and come back.
///
/// An error on [updates] leaves the document as it is: listen to the stream
/// yourself to tell the person about it. The view does not own [updates];
/// whoever created the producer closes it.
class TagflowStreamView extends StatefulWidget {
  /// Creates a view that shows [initial] until the first of [updates].
  const TagflowStreamView({
    required this.updates,
    this.initial,
    this.registry,
    this.theme,
    this.onLink,
    this.onTask,
    this.onImage,
    this.selectable = false,
    this.onCopyCode,
    super.key,
  }) : _stream = null;

  /// Creates a view of what [stream] has read so far and everything it
  /// reads from now on. Pass another stream to show another answer.
  TagflowStreamView.markdown(
    MarkdownStream stream, {
    this.registry,
    this.theme,
    this.onLink,
    this.onTask,
    this.onImage,
    this.selectable = false,
    this.onCopyCode,
    super.key,
  }) : _stream = stream,
       updates = stream.updates,
       initial = null;

  // Read when the view starts to listen, so nothing is lost between the
  // widget and its first frame.
  final MarkdownStream? _stream;

  /// The updates to render.
  final Stream<DocumentUpdate> updates;

  /// The document to show before the first update. Empty when null.
  final TagflowDocument? initial;

  /// See [TagflowView.registry].
  final TagflowRegistry? registry;

  /// See [TagflowView.theme].
  final TagflowTheme? theme;

  /// See [TagflowView.onLink].
  final ValueChanged<Uri>? onLink;

  /// See [TagflowView.onTask].
  final ValueChanged<ListItem>? onTask;

  /// See [TagflowView.onImage].
  final ValueChanged<ImageBlock>? onImage;

  /// See [TagflowView.selectable].
  final bool selectable;

  /// See [TagflowView.onCopyCode].
  final ValueChanged<CodeBlock>? onCopyCode;

  @override
  State<TagflowStreamView> createState() => _TagflowStreamViewState();
}

class _TagflowStreamViewState extends State<TagflowStreamView> {
  StreamSubscription<DocumentUpdate>? _updates;
  late TagflowDocument _document;
  var _hasUpdates = false;

  // Told apart by number, so that another stream starts with new blocks
  // although its ids are the same.
  var _streams = 0;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void didUpdateWidget(TagflowStreamView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.updates == widget.updates) {
      if (!_hasUpdates && widget.initial != oldWidget.initial) {
        _document = widget.initial ?? TagflowDocument.empty();
      }
      return;
    }
    unawaited(_updates?.cancel());
    _streams++;
    _listen();
  }

  @override
  void dispose() {
    unawaited(_updates?.cancel());
    super.dispose();
  }

  void _listen() {
    _hasUpdates = false;
    _document =
        widget._stream?.document ?? widget.initial ?? TagflowDocument.empty();
    _updates = widget.updates.listen(
      (update) => setState(() {
        _document = update.document;
        _hasUpdates = true;
      }),
      onError: (Object _) {},
    );
  }

  @override
  Widget build(BuildContext context) => ViewScopeBuilder(
    registry: widget.registry,
    theme: widget.theme,
    callbacks: ViewCallbacks(
      onLink: widget.onLink,
      onTask: widget.onTask,
      onImage: widget.onImage,
      onCopyCode: widget.onCopyCode,
    ),
    builder: (context, scope) => KeyedSubtree(
      key: ValueKey(_streams),
      child: buildDocument(
        context,
        document: _document,
        scope: scope,
        selectable: widget.selectable,
        entrance: _hasUpdates ? BlockEntrance.fadeIn : BlockEntrance.appear,
      ),
    ),
  );
}
