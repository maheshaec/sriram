import 'ui.dart';

class Stock extends StatefulWidget {
  const Stock({super.key});
  @override
  State<Stock> createState() => _StockState();
}

class _StockState extends State<Stock> {
  String filter = '';
  @override
  Widget build(
    BuildContext context,
  ) => rowsView(shop.list('products').orderBy('name'), (all) {
    final items = all.where((p) => p['deleted'] != true).toList();
    return feed([
      ActionButton(t('New product', 'புதிய பொருள்'), () async {
        await open(context, const ProductForm());
      }, icon: Icons.add),
      if (items.isEmpty)
        ActionButton(
          t('Add starter vegetables', 'மாதிரி காய்கறிகள் சேர்'),
          shop.seed,
          muted: true,
        ),
      if (items.isNotEmpty)
        ActionButton(
          t('Share today’s prices', 'இன்றைய விலை பகிர்'),
          () async => shareText(
            [
              'Green Star • $today',
              ...items
                  .where((p) => p.active && p.n('stock') > 0)
                  .map(priceLine),
            ].join('\n'),
          ),
          muted: true,
        ),
      space(),
      search((s) => setState(() => filter = s.toLowerCase())),
      for (final p in items.where(
        (p) => '${p.s("name")} ${p.s("ta")}'.toLowerCase().contains(filter),
      ))
        panel([
          ListTile(
            leading: art(p.s('image'), 46),
            contentPadding: EdgeInsets.zero,
            title: Text(nameOf(p)),
            subtitle: Text(
              '${money(p.n("price"))}/${p.s("unit")} • ${quantity(p.n("stock"), p.s("unit"))}',
            ),
            trailing: Switch(
              value: p.active,
              onChanged: (v) => guard(() => shop.productState(p.id, v)),
            ),
            onTap: () => open(context, ProductForm(p: p)),
          ),
          if (p.n('stock') <= p.n('low'))
            note(t('Low stock', 'குறைந்த இருப்பு'), warning: true),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            children: [
              TextButton.icon(
                onPressed: () => open(context, Movement(p)),
                icon: const Icon(Icons.inventory_2_outlined),
                label: Text(t('Manage stock', 'கையிருப்பு')),
              ),
              IconButton(
                onPressed: () => open(context, ProductForm(p: p)),
                icon: const Icon(Icons.edit_outlined),
              ),
              IconButton(
                onPressed: () => guard(() async {
                  if (await confirm(
                    context,
                    nameOf(p),
                    t(
                      'Delete from catalog? History is retained.',
                      'பட்டியலிலிருந்து நீக்கவா? பழைய பதிவுகள் இருக்கும்.',
                    ),
                  ))
                    await shop.productState(p.id, false, delete: true);
                }),
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
        ]),
    ]);
  });
}

class ProductForm extends StatefulWidget {
  final RowData? p;
  const ProductForm({super.key, this.p});
  @override
  State<ProductForm> createState() => _ProductFormState();
}

class _ProductFormState extends State<ProductForm> {
  late final p =
      widget.p ??
      <String, dynamic>{
        'unit': 'kg',
        'image': 'basket',
        'category': 'Vegetables',
      };
  late final id = widget.p?.id ?? shop.next();
  late final fields = {
    for (final k in ['name', 'ta', 'category', 'low', 'price', 'cost'])
      k: TextEditingController(
        text: switch (k) {
          'low' => '${p.n(k)}',
          'price' => decimal(p.n(k)),
          'cost' => '0',
          _ => p.s(k),
        },
      ),
  };
  late String unit = p.s('unit'), image = p.s('image');
  late bool active = p.active;
  late final Future<void> load = fetch();
  Future<void> fetch() async {
    if (widget.p != null) {
      final inv = await shop.read('inventory', id);
      if (mounted) fields['cost']!.text = decimal(inv.n('cost'));
    }
  }

  @override
  void dispose() {
    for (final c in fields.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(t('Product', 'பொருள்'))),
    body: FutureBuilder(
      future: load,
      builder: (_, snapshot) {
        if (snapshot.hasError) return empty(errorText(snapshot.error!));
        if (snapshot.connectionState != ConnectionState.done) return loading();
        return feed([
          Wrap(
            spacing: 5,
            children: [
              for (final img in pictures)
                IconButton(
                  onPressed: () => setState(() => image = img),
                  style: IconButton.styleFrom(
                    backgroundColor: image == img ? mint : Colors.white,
                  ),
                  icon: art(img, 42),
                ),
            ],
          ),
          field('English', fields['name']!),
          field('தமிழ்', fields['ta']!),
          field(t('Category', 'வகை'), fields['category']!),
          if (widget.p == null)
            choices(
              ['kg', '100g', 'pc'],
              unit,
              (u) => setState(() => unit = u),
            ),
          field(
            '${t("Cost", "அடக்க விலை")} ₹/$unit',
            fields['cost']!,
            number: true,
          ),
          field(
            '${t("Price", "விற்பனை விலை")} ₹/$unit',
            fields['price']!,
            number: true,
          ),
          field(
            '${t("Low stock alert", "குறைந்த இருப்பு")} (${unit == "pc" ? "pc" : "g"})',
            fields['low']!,
            number: true,
          ),
          SwitchListTile(
            title: Text(t('Show in shop', 'கடையில் காட்டு')),
            value: active,
            onChanged: (v) => setState(() => active = v),
          ),
          ActionButton(t('Save product', 'பதிவு செய்'), () async {
            String val(String k) => fields[k]!.text;
            await shop.saveProduct(
              id,
              {
                'name': clean(val('name')),
                'ta': clean(val('ta')),
                'category': clean(val('category')),
                'price': paise(val('price')),
                'low': whole(val('low')),
                'unit': unit,
                'active': active,
                'image': image,
              },
              paise(val('cost')),
              create: widget.p == null,
            );
            if (context.mounted) Navigator.pop(context);
          }),
        ]);
      },
    ),
  );
}

class Movement extends StatefulWidget {
  final RowData p;
  const Movement(this.p, {super.key});
  @override
  State<Movement> createState() => _MovementState();
}

class _MovementState extends State<Movement> {
  late final p = widget.p;
  String type = 'Purchase', keyId = shop.next();
  final qty = TextEditingController(),
      cost = TextEditingController(),
      reason = TextEditingController();
  @override
  void dispose() {
    qty.dispose();
    cost.dispose();
    reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => page(nameOf(p), [
    docView(
      shop.ref('products', p.id),
      (data) => pair(
        t('In stock', 'கையிருப்பு'),
        quantity(data.n('stock'), p.s('unit')),
        bold: true,
      ),
    ),
    choices(
      ['Purchase', 'Count', 'Damaged', 'Expired', 'Waste'],
      type,
      (v) => setState(() => type = v),
    ),
    field(
      '${type == "Count" ? t("Set actual stock", "உண்மை இருப்பு") : t("Quantity", "அளவு")} (${p.s("unit") == "pc" ? "pc" : "g"})',
      qty,
      number: true,
    ),
    if (type == 'Purchase')
      field(
        '${t("Purchase price", "கொள்முதல் விலை")} ₹/${p.s("unit")}',
        cost,
        number: true,
      ),
    field(
      type == 'Purchase'
          ? t('Note (optional)', 'குறிப்பு')
          : t('Reason', 'காரணம்'),
      reason,
    ),
    ActionButton(t('Update stock', 'இருப்பை மாற்று'), () async {
      await shop.movement(
        keyId,
        p.id,
        type,
        whole(qty.text),
        type == 'Purchase' ? paise(cost.text) : 0,
        reason.text,
      );
      keyId = shop.next();
      qty.clear();
      reason.clear();
    }),
    heading(t('Stock history', 'இருப்பு விவரம்')),
    History(
      shop.recent('stock_transactions').where('product', isEqualTo: p.id),
      (r) => ListTile(
        title: Text('${r.s("type")} • ${r.s("day")}'),
        subtitle: Text('${r.s("invoice")} ${r.s("reason")}'),
        trailing: Text(quantity(r.n('delta'), p.s('unit'))),
      ),
    ),
  ]);
}
