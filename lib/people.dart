import 'ui.dart';
import 'history.dart';

class People extends StatefulWidget {
  final bool select;
  const People({super.key, this.select = false});
  @override
  State<People> createState() => _PeopleState();
}

class _PeopleState extends State<People> {
  String filter = '', status = 'All';
  @override
  Widget build(BuildContext context) {
    final numeric = RegExp(r'^[0-9]+$').hasMatch(filter);
    final field = numeric ? 'phone' : 'name';
    var query = shop.list('customers');
    if (widget.select || status != 'All')
      query = query.where(
        'active',
        isEqualTo: widget.select || status == 'Active',
      );
    query = query.orderBy(field);
    if (filter != '') query = query.startAt([filter]).endAt(['$filter\uf8ff']);
    return page(t('Customers', 'வாடிக்கையாளர்கள்'), [
      ActionButton(t('Register customer', 'புதிய வாடிக்கையாளர்'), () async {
        final phone = await open<String>(context, const NewPerson());
        if (widget.select && context.mounted && phone != null)
          Navigator.pop(context, phone);
      }, icon: Icons.person_add_alt),
      if (!widget.select) ...[
        heading(t('Verify accounts', 'கணக்கைச் சரிபார்')),
        History(
          shop.recent('link_requests').where('state', isEqualTo: 'pending'),
          (p) => panel([
            Text('${p.s("name")} • ${p.s("phone")}'),
            Text(p.s('email')),
            ActionButton(t('Verify & link', 'சரிபார்த்து இணை'), () async {
              if (await confirm(
                context,
                t('Verify number ownership', 'எண்ணை உறுதி செய்'),
                t(
                  'Verify ${p.s("phone")} in person or call the saved number. Confirm they control ${p.s("email")}. This grants access to past bills and rewards.',
                  'பதிவான எண்ணுக்கு அழைத்து மின்னஞ்சலை உறுதி செய்யவும். பழைய பில்களையும் புள்ளிகளையும் காண அனுமதி வழங்கப்படும்.',
                ),
              ))
                await shop.reviewLink(p, true);
            }),
            ActionButton(
              t('Reject', 'நிராகரி'),
              () async => shop.reviewLink(p, false),
              muted: true,
            ),
          ]),
        ),
        heading(t('Directory', 'பட்டியல்')),
        choices(
          ['All', 'Active', 'Inactive'],
          status,
          (v) => setState(() => status = v),
        ),
      ],
      note(
        t(
          'Enter the start of a name (case sensitive) or mobile number.',
          'பெயரின் முதல் எழுத்து அல்லது கைபேசி எண்.',
        ),
      ),
      search((v) => setState(() => filter = v.trim())),
      History(
        query,
        (p) => ListTile(
          leading: Icon(p.active ? Icons.person_outline : Icons.block),
          title: Text(p.s('name')),
          subtitle: Text(p.id),
          trailing: Text(money(p.n('spent'))),
          onTap: () {
            if (widget.select) {
              Navigator.pop(context, p.id);
            } else {
              open(context, Person(p.id));
            }
          },
        ),
        key: ValueKey('$filter$status'),
      ),
    ]);
  }
}

class NewPerson extends StatefulWidget {
  const NewPerson({super.key});
  @override
  State<NewPerson> createState() => _NewPersonState();
}

class _NewPersonState extends State<NewPerson> {
  final name = TextEditingController(),
      number = TextEditingController(),
      email = TextEditingController();
  @override
  void dispose() {
    name.dispose();
    number.dispose();
    email.dispose();
    super.dispose();
  }

  @override
  Widget build(
    BuildContext context,
  ) => page(t('New customer', 'புதிய வாடிக்கையாளர்'), [
    field(t('Name', 'பெயர்'), name),
    field(t('Mobile', 'கைபேசி'), number, keyboard: TextInputType.phone),
    field(
      t('Email (optional)', 'மின்னஞ்சல் (விருப்பம்)'),
      email,
      keyboard: TextInputType.emailAddress,
    ),
    note(
      t(
        'Confirm the number in person. A WhatsApp customer can earn points without an app.',
        'எண்ணை நேரில் சரிபார்க்கவும். செயலி இல்லாமலும் புள்ளிகளைப் பெறலாம்.',
      ),
    ),
    ActionButton(t('Save verified customer', 'பதிவு செய்'), () async {
      final phone = mobile(number.text);
      await shop.register(name.text, phone, email.text);
      if (context.mounted) Navigator.pop(context, phone);
    }),
  ]);
}

class Person extends StatelessWidget {
  final String phone;
  const Person(this.phone, {super.key});
  @override
  Widget build(BuildContext context) => page(phone, [
    docView(
      shop.ref('customers', phone),
      (p) => panel([
        heading(p.s('name')),
        Text(p.s('email')),
        note('${t("Registered", "பதிவு")} ${localDate(p)}'),
        pair(t('Purchases', 'கொள்முதல்'), '${p.n("purchases")}'),
        pair(t('Last purchase', 'கடைசியாக வாங்கியது'), p.s('lastDay')),
        pair(t('Spent', 'செலவு'), money(p.n('spent'))),
        pair(t('Discounts', 'தள்ளுபடி'), money(p.n('discounts'))),
        ActionButton(
          p.active ? t('Deactivate', 'முடக்கு') : t('Activate', 'செயல்படுத்து'),
          () async {
            if (await confirm(
              context,
              p.s('name'),
              t('Change access for this customer?', 'அணுகலை மாற்றவா?'),
            ))
              await shop.toggleCustomer(phone, !p.active);
          },
          muted: true,
        ),
      ]),
    ),
    docView(
      shop.ref('reward_wallets', phone),
      (w) => WalletView(phone, w, admin: true),
    ),
    heading(t('Invoices', 'பில்கள்')),
    InvoiceList(phone: phone, admin: true),
  ]);
}
