import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tagflow/tagflow.dart';
import 'package:tagflow_flutter/tagflow_flutter.dart';
import 'package:tagflow_math/tagflow_math.dart';

void main() {
  testWidgets('should typeset the math of a document', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFFFFFFFF),
        builder: (_, _) => TagflowScope(
          registry: tagflowMath,
          child: TagflowView(
            document: const MarkdownAdapter().parse(
              'Take \$x^2\$ first.\n\n\$\$\ny + 1\n\$\$',
            ),
          ),
        ),
      ),
    );
    expect(find.byType(TagflowMath), findsOneWidget);
    expect(find.bySemanticsLabel('y plus 1'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('x squared')), findsOneWidget);
    handle.dispose();
  });

  testWidgets('should keep links on math and copy it as TeX', (tester) async {
    final opened = <Uri>[];
    String? copied;
    await tester.pumpWidget(
      WidgetsApp(
        color: const Color(0xFFFFFFFF),
        builder: (_, _) => TagflowScope(
          registry: tagflowMath,
          child: Overlay.wrap(
            child: SelectableRegion(
              selectionControls: emptyTextSelectionControls,
              onSelectionChanged: (content) => copied = content?.plainText,
              child: TagflowView(
                document: const MarkdownAdapter().parse(
                  'See [\$x+y\$](https://a.com) now.\n\n\$\$\nz\n\$\$',
                ),
                onLink: opened.add,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    tester
        .state<SelectableRegionState>(find.byType(SelectableRegion))
        .selectAll();
    await tester.pump();
    expect(copied, 'See \$x+y\$ now.\n\$\$z\$\$\n');

    await tester.tap(find.byType(TagflowSelectable).first);
    expect(opened, [Uri.parse('https://a.com')]);
  });
}
