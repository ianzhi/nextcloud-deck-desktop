import 'package:flutter_nc_deck/src/providers/providers.dart';
import 'package:flutter_nc_deck/src/ui/widgets/mobile_tabs.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('底部标签栏在「看板」与「我的」之间切换', (tester) async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: DeckTabBar())),
      ),
    );

    expect(container.read(panelViewProvider), PanelView.board);
    expect(find.text('看板'), findsOneWidget);
    expect(find.text('我的'), findsOneWidget);

    await tester.tap(find.text('我的'));
    await tester.pumpAndSettle();
    expect(container.read(panelViewProvider), PanelView.settings);

    await tester.tap(find.text('看板'));
    await tester.pumpAndSettle();
    expect(container.read(panelViewProvider), PanelView.board);
  });
}
