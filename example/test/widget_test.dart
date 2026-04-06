import 'package:flutter_test/flutter_test.dart';

import 'package:thermal_printer_plugin_example/main.dart';

void main() {
  testWidgets('renders printer controls', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());

    expect(find.text('Thermal Printer Demo'), findsOneWidget);
    expect(find.text('Connect'), findsOneWidget);
    expect(find.text('Print Text'), findsOneWidget);
    expect(find.text('Disconnect'), findsOneWidget);
    expect(find.text('Discovered printers'), findsOneWidget);
  });
}
