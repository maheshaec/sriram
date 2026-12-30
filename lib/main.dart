import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/services.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ui.dart';
import 'admin.dart';
import 'market.dart';
import 'history.dart';

const adminApp = appFlavor == 'admin';
const emulator = bool.fromEnvironment('EMULATOR');
const merchant = 'greenstarvegetable6@gmail.com';
const project = String.fromEnvironment('PROJECT_ID');
final google = GoogleSignIn.instance;

Future<void> connect(RowData config) async {
  await Firebase.initializeApp(
    options: FirebaseOptions(
      apiKey: emulator ? 'emulator-api-key' : config.s('API_KEY'),
      appId: emulator
          ? '1:1234567890:android:1234567890abcdef'
          : config.s('APP_ID'),
      messagingSenderId: emulator ? '1234567890' : config.s('SENDER_ID'),
      projectId: emulator ? 'demo-greenstar' : config.s('PROJECT_ID'),
    ),
  );
  shop = Store(FirebaseFirestore.instance, FirebaseAuth.instance);
  shop.db.settings = const Settings(
    persistenceEnabled: true,
    cacheSizeBytes: 40 * 1024 * 1024,
  );
  if (emulator) {
    await shop.auth.useAuthEmulator(
      '10.0.2.2',
      9199,
      automaticHostMapping: false,
    );
    shop.db.useFirestoreEmulator('10.0.2.2', 8180, automaticHostMapping: false);
  } else {
    await google.initialize(
      serverClientId: config.s('WEB_ID').isEmpty ? null : config.s('WEB_ID'),
    );
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  prefs = await SharedPreferences.getInstance();
  tamil.value = prefs.getBool('ta') ?? false;
  const config = <String, dynamic>{
    'PROJECT_ID': project,
    'SENDER_ID': String.fromEnvironment('SENDER_ID'),
    'API_KEY': String.fromEnvironment('API_KEY'),
    'APP_ID': String.fromEnvironment('APP_ID'),
    'WEB_ID': String.fromEnvironment('WEB_ID'),
  };
  try {
    check(
      emulator || (project.isNotEmpty && config.s('WEB_ID').isNotEmpty),
      'Build this app with its Firebase configuration.',
    );
    await connect(config);
    runApp(const GreenStar());
  } catch (e) {
    runApp(
      MaterialApp(
        home: Scaffold(body: SafeArea(child: empty(errorText(e)))),
      ),
    );
  }
}

class GreenStar extends StatelessWidget {
  const GreenStar({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: tamil,
    builder: (_, ta, child) => MaterialApp(
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: messenger,
      title: adminApp ? 'Green Star Admin' : 'Green Star',
      locale: Locale(ta ? 'ta' : 'en'),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const [Locale('en'), Locale('ta')],
      theme: ThemeData(
        useMaterial3: true,
        scaffoldBackgroundColor: cream,
        colorScheme: ColorScheme.fromSeed(
          seedColor: green,
          primary: green,
          surface: Colors.white,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: cream,
          foregroundColor: ink,
          centerTitle: false,
          titleTextStyle: TextStyle(
            fontWeight: FontWeight.w800,
            color: ink,
            fontSize: 21,
          ),
        ),
        navigationBarTheme: const NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: mint,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: Color(0xffcedbd0)),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(minimumSize: const Size(40, 50)),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(minimumSize: const Size(40, 48)),
        ),
      ),
      home: Gate(key: ValueKey(ta)),
    ),
  );
}

Future<void> signOut() async {
  await shop.auth.signOut();
  if (!emulator) await google.signOut();
}

class Gate extends StatelessWidget {
  const Gate({super.key});
  @override
  Widget build(BuildContext context) => StreamBuilder<User?>(
    stream: shop.auth.userChanges(),
    builder: (c, snap) {
      if (snap.connectionState == ConnectionState.waiting)
        return Scaffold(body: loading());
      final user = snap.data;
      if (user == null) return const Login();
      final exit = IconButton(
        onPressed: () => guard(signOut),
        icon: const Icon(Icons.logout),
      );
      if (!user.emailVerified)
        return page(
          t('Verify email', 'மின்னஞ்சலை சரிபார்க்கவும்'),
          [
            Text(user.email ?? ''),
            note(
              t(
                'Open the verification link sent to your inbox.',
                'மின்னஞ்சலில் உள்ள இணைப்பைத் திறக்கவும்.',
              ),
            ),
            ActionButton(t('Send link', 'இணைப்பை அனுப்பு'), () async {
              await user.sendEmailVerification();
              notice(t('Email sent', 'அனுப்பப்பட்டது'));
            }),
            ActionButton(t('I verified my email', 'சரிபார்த்தேன்'), () async {
              await user.reload();
              await shop.auth.currentUser?.getIdToken(true);
            }),
          ],
          actions: [exit],
        );
      if (!adminApp) return const CustomerGate();
      return Scaffold(
        appBar: AppBar(
          title: const Text('Green Star'),
          actions: [language(), exit],
        ),
        body: StreamBuilder(
          stream: shop
              .ref('admins', user.uid)
              .snapshots(includeMetadataChanges: true),
          builder: (c, s) {
            if (s.hasError) return empty(errorText(s.error!));
            if (!s.hasData) return loading();
            if (s.data!.metadata.isFromCache)
              return empty(
                t(
                  'Go online to verify administrator access.',
                  'நிர்வாக அணுகலைச் சரிபார்க்க இணையம் தேவை.',
                ),
              );
            if (s.data!.data()?['enabled'] != true)
              return feed([
                heading(
                  t('Administrator approval needed', 'நிர்வாக அனுமதி தேவை'),
                ),
                SelectableText('${user.email}\nUID  ${user.uid}'),
              ]);
            return const AdminHome();
          },
        ),
      );
    },
  );
}

class Login extends StatefulWidget {
  const Login({super.key});
  @override
  State<Login> createState() => _LoginState();
}

class _LoginState extends State<Login> {
  final email = TextEditingController(text: adminApp ? merchant : ''),
      password = TextEditingController();
  bool register = false;
  @override
  void dispose() {
    email.dispose();
    password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(alignment: Alignment.centerRight, child: language()),
              Center(child: art('tomato', 108)),
              space(),
              const Text(
                'Green Star',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: ink,
                  fontWeight: FontWeight.w900,
                  fontSize: 36,
                  letterSpacing: -1.5,
                ),
              ),
              Center(
                child: note(
                  adminApp
                      ? t('Shop administrator', 'கடை நிர்வாகி')
                      : t('Fresh from the cart', 'புதிய காய்கறிகள்'),
                ),
              ),
              space(25),
              field(
                t('Email', 'மின்னஞ்சல்'),
                email,
                keyboard: TextInputType.emailAddress,
              ),
              field(t('Password', 'கடவுச்சொல்'), password, secret: true),
              space(),
              ActionButton(
                register ? t('Register', 'பதிவு') : t('Sign in', 'உள்நுழை'),
                () async {
                  final mail = email.text.trim(), pass = password.text;
                  if (register) {
                    final credential = await shop.auth
                        .createUserWithEmailAndPassword(
                          email: mail,
                          password: pass,
                        );
                    await credential.user!.sendEmailVerification();
                  } else {
                    await shop.auth.signInWithEmailAndPassword(
                      email: mail,
                      password: pass,
                    );
                  }
                },
              ),
              if (!emulator)
                ActionButton(
                  t('Continue with Google', 'Google மூலம் தொடரவும்'),
                  () async {
                    final account = await google.authenticate();
                    await shop.auth.signInWithCredential(
                      GoogleAuthProvider.credential(
                        idToken: account.authentication.idToken,
                      ),
                    );
                  },
                  muted: true,
                  icon: Icons.account_circle_outlined,
                ),
              if (!adminApp)
                TextButton(
                  onPressed: () => setState(() => register = !register),
                  child: Text(
                    register
                        ? t('Already registered? Sign in', 'உள்நுழை')
                        : t('Create an account', 'கணக்கை உருவாக்கு'),
                  ),
                ),
              TextButton(
                onPressed: () => guard(() async {
                  await shop.auth.sendPasswordResetEmail(
                    email: email.text.trim(),
                  );
                  notice(t('Check your email', 'மின்னஞ்சலைப் பார்க்கவும்'));
                }),
                child: Text(t('Reset password', 'கடவுச்சொல் மாற்று')),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class CustomerGate extends StatelessWidget {
  const CustomerGate({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Green Star'),
      actions: [
        language(),
        IconButton(
          onPressed: () => guard(signOut),
          icon: const Icon(Icons.logout),
        ),
      ],
    ),
    body: docView(shop.ref('link_requests', shop.uid), (link) {
      if (link.s('state') == 'approved') {
        final phone = link.s('phone');
        return docView(
          shop.ref('customers', phone),
          (person) => docView(
            shop.ref('reward_wallets', phone),
            (wallet) => CustomerHome(phone: phone, wallet: wallet),
          ),
        );
      }
      if (link.s('state') == 'pending')
        return feed([
          heading(
            t(
              'Waiting for shop approval',
              'கடை ஒப்புதலுக்காகக் காத்திருக்கிறது',
            ),
          ),
          Text(link.s('phone')),
          note(
            t(
              'Ask the shop to verify your number. Your previous purchases and points stay with your record.',
              'உங்கள் எண்ணை கடைக்காரரிடம் உறுதி செய்யவும்.',
            ),
          ),
          const Market(browseOnly: true),
        ]);
      return LinkForm(rejected: link.s('state') == 'rejected');
    }),
  );
}

class LinkForm extends StatefulWidget {
  final bool rejected;
  const LinkForm({super.key, required this.rejected});
  @override
  State<LinkForm> createState() => _LinkFormState();
}

class _LinkFormState extends State<LinkForm> {
  final name = TextEditingController(text: shop.auth.currentUser?.displayName),
      phone = TextEditingController();
  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => feed([
    heading(t('Your details', 'உங்கள் விவரங்கள்')),
    if (widget.rejected)
      note(
        t(
          'Please check the mobile number with the shop and retry.',
          'எண்ணைச் சரிபார்த்து மீண்டும் முயற்சிக்கவும்.',
        ),
        warning: true,
      ),
    field(t('Name', 'பெயர்'), name),
    field(
      t('Mobile number', 'கைபேசி எண்'),
      phone,
      keyboard: TextInputType.phone,
    ),
    ActionButton(
      t('Request verification', 'சரிபார்க்க அனுப்பு'),
      () async => shop.requestLink(name.text, phone.text),
    ),
  ]);
}

class CustomerHome extends StatefulWidget {
  final String phone;
  final RowData wallet;
  const CustomerHome({super.key, required this.phone, required this.wallet});
  @override
  State<CustomerHome> createState() => _CustomerHomeState();
}

class _CustomerHomeState extends State<CustomerHome> {
  int index = 0;
  final cart = <String, int>{};
  @override
  Widget build(BuildContext context) => Scaffold(
    body: switch (index) {
      0 => Market(phone: widget.phone, wallet: widget.wallet, cart: cart),
      1 => feed([WalletView(widget.phone, widget.wallet)]),
      _ => feed([
        heading(t('Purchases', 'வாங்கியவை')),
        InvoiceList(
          phone: widget.phone,
          reorder: (items) {
            setState(() {
              cart
                ..clear()
                ..addAll(items);
              index = 0;
            });
          },
        ),
      ]),
    },
    bottomNavigationBar: NavigationBar(
      selectedIndex: index,
      onDestinationSelected: (v) => setState(() => index = v),
      destinations: [
        NavigationDestination(
          icon: const Icon(Icons.storefront),
          label: t('Shop', 'கடை'),
        ),
        NavigationDestination(
          icon: const Icon(Icons.account_balance_wallet_outlined),
          label: t('Rewards', 'புள்ளிகள்'),
        ),
        NavigationDestination(
          icon: const Icon(Icons.receipt_long),
          label: t('Bills', 'பில்கள்'),
        ),
      ],
    ),
  );
}
