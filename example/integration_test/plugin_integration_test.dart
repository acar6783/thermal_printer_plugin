import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:thermal_printer_plugin_example/main.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('example app boots', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());

    expect(find.text('Thermal Printer Demo'), findsOneWidget);
    expect(find.textContaining('Connected:'), findsOneWidget);
  });
}
