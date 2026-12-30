import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'domain.dart';

part 'checkout.dart';

typedef Doc = DocumentReference<RowData>;
typedef Snap = DocumentSnapshot<RowData>;
typedef Rows = Query<RowData>;

RowData record(Snap doc) => {...?doc.data(), 'id': doc.id};
List<RowData> records(QuerySnapshot<RowData> data) =>
    data.docs.map(record).toList();
String get today => day(indiaNow());
FieldValue get stamp => FieldValue.serverTimestamp();

class Store {
  final FirebaseFirestore db;
  final FirebaseAuth auth;
  Store(this.db, this.auth);
  String get uid => auth.currentUser!.uid;
  Doc ref(String col, String id) => db.collection(col).doc(id);
  String next() => db.collection('orders').doc().id;
  Rows list(String col) => db.collection(col);
  Rows recent(String col, [String? customer]) {
    var query = list(col);
    if (customer != null) query = query.where('customer', isEqualTo: customer);
    return query.orderBy('createdAt', descending: true);
  }

  Future<List<RowData>> pages(Rows query) async {
    final rows = <RowData>[];
    while (true) {
      final batch = await query
          .limit(200)
          .get(const GetOptions(source: Source.server));
      rows.addAll(records(batch));
      if (batch.docs.length < 200) return rows;
      query = query.startAfterDocument(batch.docs.last);
    }
  }

  Future<RowData> read(String col, String id) async =>
      (await ref(
        col,
        id,
      ).get(const GetOptions(source: Source.server))).data() ??
      {};
  Future<RowData> must(Transaction tx, String col, String id) async {
    final doc = await tx.get(ref(col, id));
    check(doc.exists, 'Missing $col record. Please refresh.');
    return doc.data()!;
  }

  void audit(
    Transaction tx,
    String action,
    String target, [
    RowData extra = const {},
  ]) {
    tx.set(ref('audit_logs', next()), {
      'admin': uid,
      'action': action,
      'target': target,
      'createdAt': stamp,
      ...extra,
    });
  }

  void summary(Transaction tx, String date, RowData changes, [int sign = 1]) {
    tx.set(ref('daily_reports', date), {
      'day': date,
      for (final e in changes.entries)
        e.key: FieldValue.increment((e.value as int) * sign),
    }, SetOptions(merge: true));
  }

  Future<void> configure(RowData settings) async {
    clean(settings.s('shop'));
    final handle = settings.s('upi');
    check(
      handle.isEmpty ||
          RegExp(r'^[\w.-]{2,128}@[a-zA-Z0-9.-]{2,64}$').hasMatch(handle),
      'Check the UPI ID.',
    );
    if (settings.s('phone').isNotEmpty) mobile(settings.s('phone'));
    await db.runTransaction((tx) async {
      tx.set(ref('business_settings', 'shop'), {
        ...settings,
        'updatedAt': stamp,
      });
      audit(tx, 'settings', 'shop', {'settings': settings});
    });
  }

  Future<void> requestLink(String name, String phone) async {
    await ref('link_requests', uid).set({
      'name': clean(name),
      'phone': mobile(phone),
      'email': auth.currentUser!.email,
      'createdAt': stamp,
      'state': 'pending',
    });
  }

  Future<void> reviewLink(RowData request, bool approve) async {
    await db.runTransaction((tx) async {
      final current = await must(tx, 'link_requests', request.id);
      final phone = mobile(current.s('phone'));
      check(
        current.s('state') == 'pending' &&
            current['createdAt'] == request['createdAt'] &&
            current.s('email') == request.s('email') &&
            phone == request.s('phone'),
        'Request changed.',
      );
      if (approve) {
        final customer = await tx.get(ref('customers', phone));
        if (customer.exists) {
          final data = customer.data()!;
          check(
            data.active && data.s('uid').isEmpty,
            'Already linked or inactive. Review customer details.',
          );
          tx.update(customer.reference, {
            'uid': request.id,
            'email': current.s('email'),
          });
        } else {
          _newCustomer(
            tx,
            phone,
            current.s('name'),
            current.s('email'),
            request.id,
          );
        }
      }
      tx.update(ref('link_requests', request.id), {
        'state': approve ? 'approved' : 'rejected',
        'reviewedAt': stamp,
      });
      audit(tx, approve ? 'link' : 'reject link', phone, {'uid': request.id});
    });
  }

  void _newCustomer(
    Transaction tx,
    String phone,
    String name,
    String email,
    String account,
  ) {
    tx.set(ref('customers', phone), {
      'name': clean(name),
      'phone': phone,
      'email': email,
      'uid': account,
      'active': true,
      'createdAt': stamp,
      'spent': 0,
      'discounts': 0,
      'purchases': 0,
    });
    tx.set(ref('reward_wallets', phone), {
      'balance': 0,
      'earned': 0,
      'redeemed': 0,
      'purchases': 0,
      'claimed': false,
      'expires': '',
    });
  }

  Future<void> register(String name, String number, String email) async {
    final phone = mobile(number);
    await db.runTransaction((tx) async {
      check(
        !(await tx.get(ref('customers', phone))).exists,
        'This number is already registered.',
      );
      _newCustomer(tx, phone, name, email.trim(), '');
      audit(tx, 'registered', phone);
    });
  }

  Future<void> toggleCustomer(String phone, bool active) =>
      db.runTransaction((tx) async {
        tx.update(ref('customers', phone), {'active': active});
        audit(tx, active ? 'activate' : 'deactivate', phone);
      });
  void ledger(
    Transaction tx,
    String key,
    String phone,
    int delta,
    int balance,
    String reason, {
    String invoice = '',
  }) {
    tx.set(ref('reward_transactions', key), {
      'customer': phone,
      'invoice': invoice,
      'delta': delta,
      'balance': balance,
      'reason': clean(reason, limit: 300),
      'day': today,
      'createdAt': stamp,
    });
  }

  Future<void> adjust(String key, String phone, int delta, String reason) =>
      db.runTransaction((tx) async {
        if ((await tx.get(ref('reward_transactions', key))).exists) return;
        final w = await must(tx, 'reward_wallets', phone);
        check(
          delta != 0 && available(w, today) + delta >= 0,
          'Check the adjustment and available points.',
        );
        final balance = available(w, today) + delta;
        if (expired(w, today) && w.n('balance') > 0)
          ledger(tx, 'expiry$key', phone, -w.n('balance'), 0, 'Expired');
        tx.update(ref('reward_wallets', phone), {
          'balance': balance,
          'earned': w.n('earned') + (delta > 0 ? delta : 0),
          if (expired(w, today)) 'expires': '',
        });
        ledger(tx, key, phone, delta, balance, reason);
        audit(tx, 'adjust points', phone, {
          'reason': clean(reason, limit: 300),
          'delta': delta,
        });
      });

  Future<void> seed() async {
    final samples =
        jsonDecode(await rootBundle.loadString('assets/products.json')) as List;
    await db.runTransaction((tx) async {
      final fresh = <RowData>[];
      for (final raw in samples) {
        final data = raw as RowData;
        if (!(await tx.get(ref('products', data.s('image')))).exists)
          fresh.add(data);
      }
      for (final p in fresh) {
        final fields = {...p}..remove('cost');
        tx.set(ref('products', p.s('image')), {
          ...fields,
          'stock': 0,
          'active': false,
          'updatedAt': stamp,
        });
        tx.set(ref('inventory', p.s('image')), {'cost': p.n('cost')});
      }
      audit(tx, 'add samples', 'products', {'count': fresh.length});
    });
  }

  Future<void> saveProduct(
    String id,
    RowData fields,
    int cost, {
    bool create = false,
  }) async {
    check(cost >= 0 && fields.n('price') > 0, 'Check the prices.');
    divisor(fields.s('unit'));
    await db.runTransaction((tx) async {
      final old = (await tx.get(ref('products', id))).data();
      check(create == (old == null), 'Product changed, reload it.');
      if (old != null)
        check(
          old.s('unit') == fields.s('unit') && old['deleted'] != true,
          'The unit cannot change after creation.',
        );
      tx.set(ref('products', id), {
        ...fields,
        if (create) 'stock': 0,
        'updatedAt': stamp,
      }, SetOptions(merge: true));
      tx.set(ref('inventory', id), {'cost': cost});
      audit(tx, 'product edit', id, {'changes': fields, 'cost': cost});
    });
  }

  Future<void> productState(String id, bool active, {bool delete = false}) =>
      db.runTransaction((tx) async {
        final p = await must(tx, 'products', id);
        check(
          (!delete || p.n('stock') == 0) && p['deleted'] != true,
          'Clear stock before deleting.',
        );
        tx.update(ref('products', id), {
          'active': active,
          'deleted': delete,
          'updatedAt': stamp,
        });
        audit(
          tx,
          delete
              ? 'delete'
              : active
              ? 'publish'
              : 'hide',
          id,
        );
      });
  Future<void> movement(
    String key,
    String product,
    String type,
    int qty,
    int cost,
    String reason,
  ) async {
    check(
      ['Purchase', 'Count', 'Damaged', 'Expired', 'Waste'].contains(type) &&
          (qty > 0 || type == 'Count'),
      'Check the stock movement.',
    );
    await db.runTransaction((tx) async {
      if ((await tx.get(ref('stock_transactions', key))).exists) return;
      final p = await must(tx, 'products', product);
      final inv = await must(tx, 'inventory', product);
      final purchase = type == 'Purchase', count = type == 'Count';
      final delta = purchase
          ? qty
          : count
          ? qty - p.n('stock')
          : -qty;
      final updated = p.n('stock') + delta;
      check(
        updated >= 0 &&
            updated <= 10000000 &&
            delta != 0 &&
            p['deleted'] != true,
        'Invalid stock change.',
      );
      final value = linePrice(
        purchase ? cost : inv.n('cost'),
        delta.abs(),
        p.s('unit'),
      );
      tx.update(ref('products', product), {
        'stock': updated,
        'updatedAt': stamp,
      });
      if (purchase)
        tx.update(ref('inventory', product), {
          'cost': weightedCost(p.n('stock'), inv.n('cost'), qty, cost),
        });
      tx.set(ref('stock_transactions', key), {
        'product': product,
        'name': p.s('name'),
        'unit': p.s('unit'),
        'type': type,
        'delta': delta,
        'value': value,
        'day': today,
        'reason': purchase ? reason : clean(reason),
        'createdAt': stamp,
      });
      if (!count)
        summary(
          tx,
          today,
          purchase ? {'purchases': value} : {'expenses': value, 'waste': value},
        );
      audit(tx, type, product, {
        'delta': delta,
        'reason': reason,
        'value': value,
      });
    });
  }

  Future<void> expense(
    String key,
    String category,
    String date,
    int amount,
    String note,
  ) => db.runTransaction((tx) async {
    if ((await tx.get(ref('expenses', key))).exists) return;
    check(
      expenseTypes.contains(category) &&
          amount > 0 &&
          date.compareTo(today) <= 0,
      'Check expense details.',
    );
    tx.set(ref('expenses', key), {
      'category': category,
      'day': date,
      'amount': amount,
      'description': clean(note, limit: 250),
      'createdAt': stamp,
    });
    summary(
      tx,
      date,
      category == 'Stock purchase'
          ? {'purchaseReceipts': amount}
          : {'expenses': amount, if (category == 'Wastage') 'waste': amount},
    );
    audit(tx, 'expense', key, {'amount': amount});
  });

  Future<void> place(
    String key,
    Map<String, int> cart,
    String phone,
    String source,
    String method,
  ) async {
    check(cart.isNotEmpty && cart.length <= 12, 'Check the basket.');
    final data = {
      'items': [
        for (final item in cart.entries) {'id': item.key, 'qty': item.value},
      ],
      'customer': phone,
      'source': source,
      'method': method,
      'status': 'pending',
      'createdAt': stamp,
    };
    if (source == 'app') {
      await ref('orders', key).set(data);
    } else {
      await db.runTransaction((tx) async {
        if ((await tx.get(ref('orders', key))).exists) return;
        if (phone.isNotEmpty)
          check(
            (await must(tx, 'customers', phone)).active,
            'Inactive customer.',
          );
        tx.set(ref('orders', key), data);
        audit(tx, 'new order', key);
      });
    }
  }

  Future<void> transition(String key, String status, String reason) =>
      db.runTransaction((tx) async {
        final order = await must(tx, 'orders', key);
        const allowed = {
          'pending': ['accepted', 'rejected', 'cancelled'],
          'accepted': ['preparing', 'cancelled'],
          'preparing': ['cancelled'],
        };
        check(
          allowed[order.s('status')]?.contains(status) ?? false,
          'Order already changed.',
        );
        if (['cancelled', 'rejected'].contains(status)) clean(reason);
        tx.update(ref('orders', key), {
          'status': status,
          'reason': reason,
          'updatedAt': stamp,
        });
        audit(tx, status, key, {'reason': reason});
      });
}
