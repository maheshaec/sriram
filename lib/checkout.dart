part of 'store.dart';

/// A quote is shown before taking money, then independently rebuilt inside
/// the write transaction. A retry uses the same invoice and payment keys.
extension Checkout on Store {
  Future<(Quote, RowData, RowData?, Map<String, int>)> _calculate(
    Transaction tx,
    Map<String, int> cart,
    String phone,
    int manual,
    String date,
  ) async {
    final settings = await must(tx, 'business_settings', 'shop');
    RowData? wallet;
    if (phone.isNotEmpty) {
      check((await must(tx, 'customers', phone)).active, 'Customer inactive.');
      wallet = await must(tx, 'reward_wallets', phone);
    }
    final products = <String, RowData>{}, costs = <String, int>{};
    for (final id in cart.keys) {
      products[id] = await must(tx, 'products', id);
      costs[id] = (await must(tx, 'inventory', id)).n('cost');
    }
    final bill = quote(
      cart: cart,
      products: products,
      settings: settings,
      today: date,
      wallet: wallet,
      costs: costs,
      manual: manual,
    );
    return (bill, settings, wallet, costs);
  }

  Future<Quote> preview(Map<String, int> cart, String phone, int manual) =>
      db.runTransaction(
        (tx) async => (await _calculate(tx, cart, phone, manual, today)).$1,
      );
  Future<RowData> checkout({
    required String key,
    required String phone,
    required Map<String, int> cart,
    required String method,
    required Quote approved,
    required bool confirmed,
    bool ordered = false,
  }) async {
    check(
      confirmed && ['cash', 'upi'].contains(method),
      'Verify receipt of the payment first.',
    );
    final date = today;
    return db.runTransaction((tx) async {
      final prior = await tx.get(ref('invoices', key));
      if (prior.exists) return record(prior);
      check(
        !(await tx.get(ref('voids', key))).exists,
        'This checkout was abandoned.',
      );
      if (ordered) {
        final order = await must(tx, 'orders', key);
        check(
          ['accepted', 'preparing'].contains(order.s('status')) &&
              order.s('customer') == phone &&
              mapEquals(cartFrom(order), cart),
          'Order changed. Reopen it.',
        );
      }
      final (q, settings, wallet, costBasis) = await _calculate(
        tx,
        cart,
        phone,
        approved.manual,
        date,
      );
      check(
        jsonEncode(approved.receipt) == jsonEncode(q.receipt) &&
            approved.cost == q.cost,
        'Prices, costs or rewards changed. Recheck the bill before collecting.',
      );
      final totals = saleTotals(q, method);
      final invoice = {
        ...q.receipt,
        'customer': phone,
        'method': method,
        'status': 'paid',
        'day': date,
        'ordered': ordered,
        'createdAt': stamp,
      };
      tx.set(ref('invoices', key), invoice);
      tx.set(ref('sales', key), {
        'totals': totals,
        'basis': costBasis,
        'admin': uid,
        'createdAt': stamp,
      });
      tx.set(ref('payments', key), {
        'status': 'paid',
        'amount': q.paid,
        'method': method,
        'admin': uid,
        'createdAt': stamp,
      });
      for (final i in q.items) {
        tx.update(ref('products', i.id), {
          'stock': FieldValue.increment(-i.n('qty')),
          'updatedAt': stamp,
        });
        _stockLine(tx, key, i, 'Sale', -1, date);
      }
      if (wallet != null) {
        if (expired(wallet, date) && wallet.n('balance') > 0)
          ledger(
            tx,
            'expiry$key',
            phone,
            -wallet.n('balance'),
            0,
            'Expired',
            invoice: key,
          );
        tx.set(
          ref('reward_wallets', phone),
          settleWallet(wallet, q, settings, date),
        );
        if (q.welcome > 0 || q.reward > 0)
          ledger(
            tx,
            key,
            phone,
            q.welcome - q.reward,
            q.after,
            q.welcome > 0 ? 'Welcome' : 'Redeemed',
            invoice: key,
          );
        tx.update(ref('customers', phone), {
          'purchases': FieldValue.increment(1),
          'spent': FieldValue.increment(q.paid),
          'discounts': FieldValue.increment(q.manual + q.reward),
          'lastDay': date,
          'lastInvoice': key,
        });
      }
      if (ordered)
        tx.update(ref('orders', key), {
          'status': 'completed',
          'updatedAt': stamp,
        });
      summary(tx, date, totals);
      audit(tx, 'sale', key, {
        'paid': q.paid,
        'method': method,
        'manual': q.manual,
      });
      return {...invoice, 'id': key};
    });
  }

  void _stockLine(
    Transaction tx,
    String key,
    RowData i,
    String type,
    int sign,
    String date,
  ) {
    tx.set(ref('stock_transactions', '${type}_${key}_${i.id}'), {
      'product': i.id,
      'name': i.s('name'),
      'unit': i.s('unit'),
      'type': type,
      'delta': sign * i.n('qty'),
      'invoice': key,
      'day': date,
      'createdAt': stamp,
    });
  }

  /// Resolve an interrupted walk-in bill before a different key can be used.
  Future<RowData?> reconcile(String key, bool ordered) =>
      db.runTransaction((tx) async {
        final prior = await tx.get(ref('invoices', key));
        if (prior.exists) return record(prior);
        if (!ordered && !(await tx.get(ref('voids', key))).exists) {
          tx.set(ref('voids', key), {'createdAt': stamp, 'admin': uid});
          audit(tx, 'abandon checkout', key);
        }
        return null;
      });
  Future<void> reverse(
    RowData receipt,
    String reason, {
    required bool refund,
  }) async {
    final key = receipt.id, phone = receipt.s('customer');
    final state = refund ? 'refunded' : 'cancelled';
    final date = today;
    String previous = '';
    if (phone.isNotEmpty) {
      final recentPaid = await recent('invoices', phone)
          .where('status', isEqualTo: 'paid')
          .limit(2)
          .get(const GetOptions(source: Source.server));
      if (recentPaid.docs.length == 2 && recentPaid.docs.first.id == key)
        previous = recentPaid.docs.last.id;
    }
    await db.runTransaction((tx) async {
      final bill = await must(tx, 'invoices', key);
      check(
        bill.s('status') == 'paid' && bill.s('customer') == phone,
        'Payment already reversed or changed.',
      );
      final sale = await must(tx, 'sales', key);
      final basis = Map<String, int>.from(sale['basis']);
      final customer = phone == '' ? null : await must(tx, 'customers', phone);
      final wallet = phone == ''
          ? null
          : await must(tx, 'reward_wallets', phone);
      final isLatest = customer?.s('lastInvoice') == key;
      RowData? prior;
      if (isLatest && customer!.n('purchases') > 1) {
        check(previous != '', 'Purchase history changed. Retry refund.');
        prior = await must(tx, 'invoices', previous);
        check(
          prior.s('status') == 'paid',
          'Purchase history changed. Retry refund.',
        );
      }
      final costs = <String, int>{};
      for (final i in bill.items) {
        final p = await must(tx, 'products', i.id);
        final inv = await must(tx, 'inventory', i.id);
        costs[i.id] = weightedCost(
          p.n('stock'),
          inv.n('cost'),
          i.n('qty'),
          basis[i.id]!,
        );
      }
      final reversal = {
        'status': state,
        'reason': clean(reason),
        'reversedAt': stamp,
      };
      tx.update(ref('invoices', key), reversal);
      tx.update(ref('payments', key), reversal);
      for (final i in bill.items) {
        tx.update(ref('products', i.id), {
          'stock': FieldValue.increment(i.n('qty')),
          'deleted': false,
          'updatedAt': stamp,
        });
        tx.update(ref('inventory', i.id), {'cost': costs[i.id]});
        _stockLine(tx, key, i, 'Return', 1, date);
      }
      if (wallet != null) {
        final nextWallet = refundWallet(wallet, bill, date);
        tx.set(ref('reward_wallets', phone), nextWallet);
        ledger(
          tx,
          'reverse$key',
          phone,
          nextWallet.n('balance') - wallet.n('balance'),
          nextWallet.n('balance'),
          '${state.toUpperCase()} • $reason',
          invoice: key,
        );
        tx.update(ref('customers', phone), {
          'purchases': FieldValue.increment(-1),
          'spent': FieldValue.increment(-bill.n('paid')),
          'discounts': FieldValue.increment(
            -bill.n('manual') - bill.n('reward'),
          ),
          if (isLatest) 'lastDay': prior?.s('day') ?? '',
          if (isLatest) 'lastInvoice': previous,
        });
      }
      if (bill['ordered'] == true) tx.update(ref('orders', key), reversal);
      summary(tx, bill.s('day'), Map<String, dynamic>.from(sale['totals']), -1);
      audit(tx, state, key, {'reason': reason, 'paid': bill.n('paid')});
    });
  }
}
