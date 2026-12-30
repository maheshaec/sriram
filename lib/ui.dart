import 'package:firebase_auth/firebase_auth.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'store.dart';
import 'domain.dart';
export 'domain.dart';
export 'store.dart';

export 'package:material_ui/material_ui.dart';

late Store shop;
late SharedPreferences prefs;
final tamil = ValueNotifier(false);
String t(String en, String ta) => tamil.value ? ta : en;
String nameOf(RowData p) => t(p.s('name'), p.s('ta'));
const green = Color(0xff116342),
    ink = Color(0xff133d30),
    mint = Color(0xffe5f5e9),
    cream = Color(0xfff6f8f3),
    orange = Color(0xffb3411c);
final messenger = GlobalKey<ScaffoldMessengerState>();
void notice(String msg) {
  messenger.currentState
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(msg)));
}

String errorText(Object e) {
  if (e is ShopError) return e.message;
  if (e is FirebaseAuthException) return e.message ?? e.code;
  if (e is FirebaseException)
    return switch (e.code) {
      'permission-denied' => t(
        'Access denied. Check your account and shop approval.',
        'அணுகல் இல்லை. கணக்கு ஒப்புதலைச் சரிபார்க்கவும்.',
      ),
      'unavailable' || 'deadline-exceeded' => t(
        'Connection lost. Reconnect and check before retrying.',
        'இணைப்பை மீட்டுப் பதிவைச் சரிபார்க்கவும்.',
      ),
      _ => e.message ?? e.code,
    };
  return t(
    'Unable to complete this action. Please try again.',
    'செயலை முடிக்க முடியவில்லை. மீண்டும் முயற்சிக்கவும்.',
  );
}

Future<void> guard(Future<void> Function() work) async {
  try {
    await work();
  } catch (e) {
    notice(errorText(e));
  }
}

class ActionButton extends StatefulWidget {
  final String text;
  final Future<void> Function()? run;
  final IconData? icon;
  final bool muted;
  const ActionButton(
    this.text,
    this.run, {
    super.key,
    this.icon,
    this.muted = false,
  });
  @override
  State<ActionButton> createState() => _ActionButtonState();
}

class _ActionButtonState extends State<ActionButton> {
  bool busy = false;
  Future<void> execute() async {
    if (busy || widget.run == null) return;
    setState(() => busy = true);
    try {
      await guard(widget.run!);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final callback = busy || widget.run == null ? null : execute;
    final body = busy
        ? const SizedBox.square(
            dimension: 19,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.icon != null) ...[
                Icon(widget.icon, size: 20),
                const SizedBox(width: 8),
              ],
              Flexible(child: Text(widget.text, textAlign: TextAlign.center)),
            ],
          );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: widget.muted
          ? OutlinedButton(onPressed: callback, child: body)
          : FilledButton(onPressed: callback, child: body),
    );
  }
}

Widget space([double h = 12]) => SizedBox(height: h);
Widget heading(String label) => Padding(
  padding: const EdgeInsets.only(top: 12, bottom: 10),
  child: Text(
    label,
    style: const TextStyle(
      color: ink,
      fontWeight: FontWeight.w800,
      fontSize: 19,
    ),
  ),
);
Widget note(String label, {bool warning = false}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 5),
  child: Text(
    label,
    style: TextStyle(
      fontSize: 14,
      color: warning ? orange : const Color(0xff526a5c),
    ),
  ),
);
Widget empty([String? label]) => Padding(
  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 32),
  child: Center(
    child: Text(
      label ?? t('Nothing here yet', 'இன்னும் பதிவுகள் இல்லை'),
      textAlign: TextAlign.center,
    ),
  ),
);
Widget loading() => const Center(
  child: Padding(
    padding: EdgeInsets.all(20),
    child: CircularProgressIndicator(),
  ),
);
Widget panel(List<Widget> children, {Color color = Colors.white}) => Container(
  margin: const EdgeInsets.only(bottom: 10),
  padding: const EdgeInsets.all(16),
  decoration: BoxDecoration(
    color: color,
    borderRadius: BorderRadius.circular(20),
  ),
  child: Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: children,
  ),
);
Widget pair(String title, String value, {bool bold = false}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 5),
  child: Row(
    children: [
      Expanded(child: Text(title)),
      Flexible(
        child: Text(
          value,
          textAlign: TextAlign.end,
          style: TextStyle(
            fontWeight: bold ? FontWeight.w900 : FontWeight.w600,
            fontSize: bold ? 20 : 15,
            color: ink,
          ),
        ),
      ),
    ],
  ),
);
Widget art(String id, [double size = 66]) => SvgPicture.asset(
  'assets/produce/${pictures.contains(id) ? id : "basket"}.svg',
  width: size,
  height: size,
);
Widget language() => TextButton(
  onPressed: () {
    tamil.value = !tamil.value;
    prefs.setBool('ta', tamil.value);
  },
  child: Text(t('தமிழ்', 'English')),
);
Widget page(String title, List<Widget> body, {List<Widget>? actions}) =>
    Scaffold(
      appBar: AppBar(title: Text(title), actions: actions),
      body: SafeArea(child: feed(body)),
    );
Widget feed(List<Widget> children) => ListView(
  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
  children: children,
);
Future<T?> open<T>(BuildContext c, Widget child) =>
    Navigator.of(c).push<T>(MaterialPageRoute(builder: (_) => child));
Widget field(
  String label,
  TextEditingController controller, {
  bool number = false,
  bool secret = false,
  ValueChanged<String>? change,
  TextInputType? keyboard,
}) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 6),
  child: TextField(
    controller: controller,
    keyboardType:
        keyboard ??
        (number
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.text),
    obscureText: secret,
    autocorrect: !secret,
    onChanged: change,
    decoration: InputDecoration(labelText: label),
  ),
);
Widget search(ValueChanged<String> change) => Padding(
  padding: const EdgeInsets.only(bottom: 10),
  child: TextField(
    onChanged: change,
    decoration: InputDecoration(
      prefixIcon: const Icon(Icons.search),
      hintText: t('Search', 'தேடவும்'),
    ),
  ),
);
Widget choices<T>(
  Iterable<T> values,
  T selected,
  ValueChanged<T> choose, {
  String Function(T)? label,
}) => Wrap(
  spacing: 7,
  children: [
    for (final v in values)
      ChoiceChip(
        showCheckmark: false,
        label: Text(label?.call(v) ?? v.toString()),
        selected: v == selected,
        onSelected: (_) => choose(v),
      ),
  ],
);
Future<bool> confirm(
  BuildContext c,
  String title,
  String body, {
  String? yes,
}) async =>
    await showDialog<bool>(
      context: c,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(body)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(t('Back', 'பின்')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(yes ?? t('Confirm', 'உறுதி')),
          ),
        ],
      ),
    ) ??
    false;
Future<String?> ask(
  BuildContext c,
  String label, {
  String value = '',
  bool number = false,
}) async {
  String raw = value;
  return showDialog<String>(
    context: c,
    builder: (ctx) => AlertDialog(
      title: Text(label),
      content: TextFormField(
        autofocus: true,
        initialValue: value,
        onChanged: (v) => raw = v,
        keyboardType: number ? TextInputType.number : null,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(t('Back', 'பின்')),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, raw.trim()),
          child: Text(t('OK', 'சரி')),
        ),
      ],
    ),
  );
}

Widget docView(Doc ref, Widget Function(RowData) render) => Live<RowData>(
  ValueKey(ref),
  () => ref.snapshots().map((s) => s.data() ?? <String, dynamic>{}),
  render,
);
Widget rowsView(Rows query, Widget Function(List<RowData>) render) =>
    Live<List<RowData>>(
      ValueKey(query),
      () => query.snapshots().map(records),
      render,
    );

/// Keep the same subscription during quantity edits, search and cart totals.
class Live<T> extends StatefulWidget {
  final Stream<T> Function() subscribe;
  final Widget Function(T) render;
  const Live(Key sourceKey, this.subscribe, this.render)
    : super(key: sourceKey);
  @override
  State<Live<T>> createState() => _LiveState<T>();
}

class _LiveState<T> extends State<Live<T>> {
  late final stream = widget.subscribe();
  @override
  Widget build(BuildContext context) => StreamBuilder<T>(
    stream: stream,
    builder: (_, snap) {
      if (snap.hasError) return empty(errorText(snap.error!));
      if (!snap.hasData) return loading();
      return widget.render(snap.requireData);
    },
  );
}

class History extends StatefulWidget {
  final Rows query;
  final Widget Function(RowData) tile;
  const History(this.query, this.tile, {super.key});
  @override
  State<History> createState() => _HistoryState();
}

class _HistoryState extends State<History> {
  int count = 20;
  @override
  Widget build(BuildContext context) => rowsView(
    widget.query.limit(count + 1),
    (data) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (data.isEmpty) empty(),
        ...data.take(count).map(widget.tile),
        if (data.length > count)
          TextButton(
            onPressed: () => setState(() => count += 20),
            child: Text(t('Show more', 'மேலும்')),
          ),
      ],
    ),
  );
}

Future<void> shareText(String data) async {
  await SharePlus.instance.share(ShareParams(text: data));
}

Future<void> whatsapp(String phone, String text) async {
  final link = Uri.https('wa.me', '/91${mobile(phone)}', {'text': text});
  if (!await launchUrl(link, mode: LaunchMode.externalApplication))
    await shareText(text);
}

String priceLine(RowData p) =>
    '${p.s("name")} / ${p.s("ta")}  ${money(p.n("price"))}/${p.s("unit")}';
Widget upi(RowData settings, int payable) {
  if (settings.s('upi').isEmpty)
    return note(
      t('Merchant UPI not configured.', 'UPI அமைக்கப்படவில்லை.'),
      warning: true,
    );
  final link = Uri(
    scheme: 'upi',
    host: 'pay',
    queryParameters: {
      'pa': settings.s('upi'),
      'pn': settings.s('shop'),
      'cu': 'INR',
      'am': decimal(payable),
    },
  ).toString().replaceAll('+', '%20');
  return panel([
    Center(
      child: QrImageView(data: link, size: 205, backgroundColor: Colors.white),
    ),
    Text(
      '${settings.s("shop")} • ${settings.s("upi")}',
      textAlign: TextAlign.center,
    ),
    note(
      t(
        'Pay only at collection after the seller confirms the final bill. Verify the payee in your UPI app.',
        'இறுதி பில்லை கடைக்காரர் உறுதி செய்த பின் பெறுநரைச் சரிபார்த்து பணம் செலுத்தவும்.',
      ),
    ),
  ]);
}
