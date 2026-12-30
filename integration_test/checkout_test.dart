import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:greenstar/main.dart' as app;
import 'package:greenstar/ui.dart';
import 'package:integration_test/integration_test.dart';

Future<void> localRequest(
  int port,
  String path,
  String method,
  RowData data,
) async {
  final http = HttpClient();
  try {
    final req = await http.openUrl(
      method,
      Uri.parse('http://10.0.2.2:$port/$path'),
    );
    req.headers.contentType = ContentType.json;
    req.headers.set('Authorization', 'Bearer owner');
    req.write(jsonEncode(data));
    final res = await req.close();
    final body = await res.transform(utf8.decoder).join();
    if (res.statusCode >= 300)
      throw Exception('Local test setup error ${res.statusCode} $body');
  } finally {
    http.close();
  }
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets(
    'verified app order, POS, rewards, inventory, payment, refund and profit',
    (tester) async {
      if (!app.emulator)
        throw StateError('Use --dart-define=EMULATOR=true only.');
      await app.connect({});
      final run = DateTime.now().microsecondsSinceEpoch.toString();
      const password = 'local-emulator-test-only';
      final admin = 'admin$run@example.org', customer = 'buyer$run@example.org';
      Future<String> create(String email) async {
        final u = (await shop.auth.createUserWithEmailAndPassword(
          email: email,
          password: password,
        )).user!;
        await localRequest(
          9199,
          'identitytoolkit.googleapis.com/v1/projects/demo-greenstar/accounts:update',
          'POST',
          {'localId': u.uid, 'emailVerified': true},
        );
        await u.reload();
        await shop.auth.currentUser!.getIdToken(true);
        return u.uid;
      }

      Future<void> login(String email) async {
        await shop.auth.signOut();
        await shop.auth.signInWithEmailAndPassword(
          email: email,
          password: password,
        );
      }

      final uid = await create(admin);
      await localRequest(
        8180,
        'v1/projects/demo-greenstar/databases/(default)/documents/admins/$uid',
        'PATCH',
        {
          'fields': {
            'enabled': {'booleanValue': true},
          },
        },
      );
      await shop.configure({...defaults, 'open': true});
      final product = shop.next(), phone = '9${run.substring(run.length - 9)}';
      await shop.saveProduct(
        product,
        {
          'name': 'Tomato',
          'ta': 'தக்காளி',
          'price': 20000,
          'unit': 'kg',
          'active': true,
          'low': 500,
          'image': 'tomato',
          'category': 'Vegetables',
        },
        12000,
        create: true,
      );
      await shop.movement(shop.next(), product, 'Purchase', 5000, 12000, '');
      await shop.register('Verified buyer', phone, '');
      await shop.auth.signOut();
      final buyer = await create(customer);
      await shop.requestLink('Buyer', phone);
      await login(admin);
      final request = record(await shop.ref('link_requests', buyer).get());
      await shop.reviewLink(request, true);
      await login(customer);
      final id = shop.next(), cart = {product: 1000};
      await shop.place(id, cart, phone, 'app', 'cash');
      await login(admin);
      await shop.transition(id, 'accepted', '');
      final baseline = await shop.read('daily_reports', today);
      final q = await shop.preview(cart, phone, 0);
      Future<RowData> pay(bool confirmed) => shop.checkout(
        key: id,
        phone: phone,
        cart: cart,
        method: 'cash',
        approved: q,
        confirmed: confirmed,
        ordered: true,
      );
      await expectLater(pay(false), throwsA(isA<ShopError>()));
      expect((await shop.read('reward_wallets', phone)).n('balance'), 0);
      final first = await pay(true);
      await pay(true);
      expect(first.n('welcome'), 100000);
      expect((await shop.read('products', product)).n('stock'), 4000);
      expect((await shop.read('orders', id)).s('status'), 'completed');
      final second = await shop.preview(cart, phone, 0);
      final paid = await shop.checkout(
        key: shop.next(),
        phone: phone,
        cart: cart,
        approved: second,
        method: 'upi',
        confirmed: true,
      );
      expect(paid.n('paid'), 15000);
      expect(paid.n('reward'), 5000);
      await shop.expense(shop.next(), 'Transport', today, 500, 'Fuel');
      final totals = await shop.read('daily_reports', today);
      expect(profit(totals) - profit(baseline), 10500);
      expect((await shop.read('products', product)).n('stock'), 3000);
      await login(customer);
      expect((await shop.read('reward_wallets', phone)).n('balance'), 95000);
      expect((await shop.read('invoices', paid.id)).n('paid'), 15000);
      await login(admin);
      await shop.reverse(paid, 'returned', refund: true);
      await expectLater(
        shop.reverse(paid, 'retry', refund: true),
        throwsA(isA<ShopError>()),
      );
      await shop.reverse(first, 'returned', refund: false);
      expect((await shop.read('reward_wallets', phone)).n('balance'), 0);
      expect((await shop.read('products', product)).n('stock'), 5000);
      expect(
        profit(await shop.read('daily_reports', today)) - profit(baseline),
        -500,
      );
      await shop.auth.signOut();
    },
    timeout: const Timeout(Duration(minutes: 4)),
  );
}
