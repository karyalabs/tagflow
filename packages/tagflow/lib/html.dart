/// Reads HTML into a Tagflow document and writes a document as HTML.
///
/// A separate library, so apps that never read HTML do not import the HTML
/// parser.
library;

export 'src/adapters/html.dart' show HtmlAdapter;
export 'src/adapters/html_writer.dart';
