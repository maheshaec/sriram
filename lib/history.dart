import 'package:cloud_firestore/cloud_firestore.dart';

import 'ui.dart';
import 'market.dart';

String localDate(RowData row) {
  final when = row['createdAt'];
  return when is Timestamp
      ? day(when.toDate().toUtc().add(const Duration(hours: 5, minutes: 30)))
      : row.s('day');
}

class WalletView extends StatelessWidget {
  final String phone;
  final RowData wallet;
  final bool admin;
  const WalletView(this.phone, this.wallet, {super.key, this.admin = false});
  @override
  Widget build(BuildContext context) {
    final balance = decimal(available(wallet, today));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        panel([
          heading(t('Reward wallet', 'புள்ளிகள்')),
          pair(t('Available points', 'இருப்பு'), balance, bold: true),
          pair(t('Earned', 'பெற்றவை'), decimal(wallet.n('earned'))),
          pair(t('Redeemed', 'பயன்படுத்தியது'), decimal(wallet.n('redeemed'))),
          if (wallet.s('expires') != '')
            pair(t('Valid through', 'கடைசி நாள்'), wallet.s('expires')),
          docView(
            shop.ref('business_settings', 'shop'),
            (s) => note(
              s['enabled'] == true
                  ? t(
                      '1 point = ₹1. First paid purchase earns ${decimal(s.n("welcome"))} points. Use up to ${s.n("percent")}% on later bills. No cash or transfers.',
                      '1 புள்ளி = ₹1. முதல் கொள்முதலுக்கு ${decimal(s.n("welcome"))} புள்ளிகள். அடுத்த பில்களில் அதிகபட்சம் ${s.n("percent")}% தள்ளுபடி. பணமாக மாற்ற முடியாது.',
                    )
                  : t(
                      'Rewards paused',
                      'புள்ளிகள் தற்காலிகமாக நிறுத்தப்பட்டுள்ளன',
                    ),
            ),
          ),
          if (admin) ...[
            ActionButton(
              'WhatsApp',
              () async => whatsapp(
                phone,
                'Your Green Star balance is $balance reward points. 1 point = ₹1.',
              ),
              muted: true,
            ),
            ActionButton(t('Adjust points', 'புள்ளிகளை மாற்று'), () async {
              final raw = await ask(
                context,
                t('Points, e.g. 25 or -10', 'புள்ளிகள் 25 அல்லது -10'),
              );
              if (raw == null || !context.mounted) return;
              final amount = raw.startsWith('-')
                  ? -paise(raw.substring(1))
                  : paise(raw);
              final reason = await ask(
                context,
                t('Required reason', 'காரணம் அவசியம்'),
              );
              if (reason == null || !context.mounted) return;
              final key = shop.next();
              if (await confirm(context, phone, '$raw • ${clean(reason)}'))
                await shop.adjust(key, phone, amount, reason);
            }),
          ],
        ], color: mint),
        heading(t('Points history', 'புள்ளி விவரம்')),
        History(
          shop.recent('reward_transactions', phone),
          (r) => ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(r.s('reason')),
            subtitle: Text('${r.s("day")}  ${r.s("invoice")}'),
            trailing: Text(decimal(r.n('delta'))),
          ),
        ),
      ],
    );
  }
}

class InvoiceList extends StatelessWidget {
  final bool admin;
  final String? phone;
  final ValueChanged<Map<String, int>>? reorder;
  const InvoiceList({super.key, this.admin = false, this.phone, this.reorder});
  @override
  Widget build(BuildContext context) => History(
    shop.recent('invoices', phone),
    (b) => Card(
      elevation: 0,
      color: Colors.white,
      child: ListTile(
        title: Text('${b.s("day")} • ${b.s("status")}'),
        subtitle: Text('${b.id}\n${b.s("customer")} ${b.s("method")}'),
        trailing: Text(money(b.n('paid'))),
        onTap: () async {
          final result = await open<Map<String, int>>(
            context,
            Receipt(b, admin: admin),
          );
          if (result != null) reorder?.call(result);
        },
      ),
    ),
  );
}

class Receipt extends StatelessWidget {
  final RowData bill;
  final bool admin;
  const Receipt(this.bill, {super.key, this.admin = false});
  @override
  Widget build(BuildContext context) => page(t('Invoice', 'பில்'), [
    docView(shop.ref('business_settings', 'shop'), (settings) {
      final text = invoiceText(bill, settings.s('shop'));
      final phone = admin ? bill.s('customer') : settings.s('phone');
      return panel([
        heading(settings.s('shop')),
        SelectableText(bill.id),
        note('${bill.s("day")} • ${bill.s("method")} • ${bill.s("status")}'),
        for (final item in bill.items)
          pair(
            '${nameOf(item)} • ${quantity(item.n("qty"), item.s("unit"))}',
            money(item.n('total')),
          ),
        const Divider(),
        pair(t('Original', 'மொத்தம்'), money(bill.n('gross'))),
        pair(t('Rewards', 'புள்ளிகள்'), money(bill.n('reward'))),
        pair(
          t('Additional discount', 'மற்ற தள்ளுபடி'),
          money(bill.n('manual')),
        ),
        pair(
          t('Amount paid', 'செலுத்தியது'),
          money(bill.n('paid')),
          bold: true,
        ),
        if (bill.s('status') != 'paid')
          note('${bill.s("status")} • ${bill.s("reason")}', warning: true),
        if (bill.s('customer') != '')
          pair(
            t('Points after purchase', 'மீதமுள்ள புள்ளிகள்'),
            decimal(bill.n('balance')),
          ),
        ActionButton(
          t('Share bill', 'பில் பகிர்'),
          () async => shareText(text),
          icon: Icons.ios_share,
        ),
        if (phone != '')
          ActionButton(
            'WhatsApp',
            () async => whatsapp(phone, text),
            muted: true,
          ),
        if (!admin)
          ActionButton(
            t('Reorder', 'மீண்டும் வாங்கு'),
            () async => Navigator.pop(context, cartFrom(bill)),
            muted: true,
          ),
        if (admin && bill.s('status') == 'paid')
          for (final refund in [true, false])
            ActionButton(
              refund
                  ? t('Full refund', 'பணம் திருப்பி அளி')
                  : t('Void sale', 'பில்லை ரத்துசெய்'),
              () async {
                final reason = await ask(
                  context,
                  t('Reason for reversal', 'ரத்துக்கான காரணம்'),
                );
                if (reason == null || !context.mounted) return;
                if (!await confirm(
                  context,
                  money(bill.n('paid')),
                  t(
                    'Confirm money has been returned or voided and all items are back. Stock and points will be reversed.',
                    'பணம் திருப்பப்பட்டது மற்றும் பொருட்கள் திரும்பியதை உறுதி செய்க. இருப்பும் புள்ளிகளும் மாற்றப்படும்.',
                  ),
                ))
                  return;
                await shop.reverse(bill, clean(reason), refund: refund);
                if (context.mounted) Navigator.pop(context);
              },
              muted: true,
            ),
      ]);
    }),
  ]);
}

class Orders extends StatefulWidget {
  const Orders({super.key});
  @override
  State<Orders> createState() => _OrdersState();
}

class _OrdersState extends State<Orders> {
  String status = 'pending';
  @override
  Widget build(BuildContext context) => feed([
    heading(t('Orders', 'ஆர்டர்கள்')),
    choices(
      [
        'pending',
        'accepted',
        'preparing',
        'completed',
        'rejected',
        'cancelled',
        'refunded',
      ],
      status,
      (v) => setState(() => status = v),
    ),
    space(),
    rowsView(shop.list('products'), (products) {
      final lookup = {for (final p in products) p.id: p};
      return History(shop.recent('orders').where('status', isEqualTo: status), (
        o,
      ) {
        final phone = o.s('customer');
        return panel([
          SelectableText(o.id),
          heading('${o.s("source")} • $phone'),
          note('${localDate(o)} • ${o.s("method")} ${o.s("reason")}'),
          for (final item in o.items)
            pair(
              nameOf(lookup[item.id] ?? {'name': item.id, 'ta': item.id}),
              quantity(item.n('qty'), lookup[item.id]?.s('unit') ?? 'kg'),
            ),
          if (['accepted', 'preparing'].contains(status))
            ActionButton(t('Bill & complete', 'பில் மற்றும் நிறைவு'), () async {
              cartFrom(o);
              await open(
                context,
                Scaffold(
                  appBar: AppBar(title: Text(o.id)),
                  body: Market(admin: true, phone: phone, order: o),
                ),
              );
            }),
          for (final action
              in (const {
                    'pending': ['accepted', 'rejected'],
                    'accepted': ['preparing', 'cancelled'],
                    'preparing': ['cancelled'],
                  }[status] ??
                  <String>[]))
            ActionButton(
              {
                'accepted': t('Accept', 'ஏற்கவும்'),
                'preparing': t('Prepare', 'தயார் செய்'),
                'rejected': t('Reject', 'மறுக்கவும்'),
                'cancelled': t('Cancel', 'ரத்துசெய்'),
              }[action]!,
              () async {
                String? reason = '';
                if (action == 'rejected' || action == 'cancelled')
                  reason = await ask(context, t('Reason', 'காரணம்'));
                if (reason != null) await shop.transition(o.id, action, reason);
              },
              muted: action == 'cancelled' || action == 'rejected',
            ),
          if (phone.isNotEmpty)
            ActionButton(
              'WhatsApp',
              () async => whatsapp(
                phone,
                'Green Star • Order ${o.id} is ${o.s("status")}. ${o.s("reason")}',
              ),
              muted: true,
            ),
        ]);
      }, key: ValueKey(status));
    }),
  ]);
}
