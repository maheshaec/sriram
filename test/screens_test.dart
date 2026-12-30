import 'package:flutter_test/flutter_test.dart';
import 'package:greenstar/main.dart' show Login;
import 'package:greenstar/market.dart';
import 'package:greenstar/ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'customer entry and registration fit a narrow handset in both languages',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
      for (final ta in [false, true]) {
        tamil.value = ta;
        await tester.pumpWidget(
          MaterialApp(key: ValueKey(ta), home: const Login()),
        );
        await tester.pumpAndSettle();
        expect(find.byType(TextField), findsNWidgets(2));
        final create = find.text(t('Create an account', 'கணக்கை உருவாக்கு'));
        await tester.ensureVisible(create);
        await tester.tap(create);
        await tester.pumpAndSettle();
        expect(find.text(t('Register', 'பதிவு')), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      tamil.value = false;
    },
  );

  testWidgets(
    'customer price estimate, payment address and bundled art render',
    (tester) async {
      const q = Quote([], 20000, 13000, 5000, 0, 0, 100000);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: feed([
              art('tomato'),
              ...billLines(q),
              upi({...defaults, 'upi': 'example@bank'}, q.paid),
            ]),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('₹150'), findsOneWidget);
      expect(find.textContaining('example@bank'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
