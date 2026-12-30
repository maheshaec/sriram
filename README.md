# Green Star Vegetables

Two independently installable Android applications use one Flutter codebase and one [Firebase Spark project](https://console.firebase.google.com/project/greenstar-vegetable6/overview). The Android product flavor selects the application at compile time. Release builds use the Firebase public client configuration in `config/`. No server, paid SMS or private service credentials are needed. The existing Fresh Rewards database is independent. These apps do not import or replace it.

| Application | Android ID | Use |
| --- | --- | --- |
| Green Star Admin | in.greenstarvegetable.admin | Billing, inventory, order acceptance, payments, customer verification, expenses and reports |
| Green Star | in.greenstarvegetable.customer | Shopping, orders, estimates, wallet, invoices and reorder |

## First opening

1. Copy the signed admin APK to the shop phone, open it from Files and authorize that file manager to install this APK. Turn the permission off afterward. Keep the admin APK on the shop phone. Customers install the customer APK. Android App Bundles are for Play Console uploads.
2. Sign into the admin app with **Continue with Google** using **greenstarvegetable6@gmail.com**. Google and email/password authentication are enabled. The administrator record is tied to a Firebase Auth UID. Only a verified email and an enabled admin record allow access. For password access use **Reset password** to set a Firebase password in the owner's inbox. There is no shared default password. If prompted, follow the email verification link and return to the app.
3. Open **More → Shop & rewards**. Set the shop name, Indian WhatsApp number, verified merchant UPI address, offer and rewards. Confirm that scanning a bill shows the intended merchant and amount on another phone. Do not enter a UPI PIN in this app. A blank UPI ID disables UPI and a blank WhatsApp number hides the shop contact shortcut. Leave the shop closed until ready.
4. Open **Stock → Add starter vegetables**. The eight bilingual examples are hidden and start with zero stock. Review example prices before use. Edit a product, choose its photo illustration, cost, rate, unit and low-stock threshold. Use **Manage stock → Purchase** to add grams or pieces at the purchase rate. Turn on the product switch. Units are fixed after creation to preserve history. To retire a product hide it, reconcile stock, then delete it. Removal retains history.
5. Open the shop under **More → Shop & rewards**. Prices and offers synchronize through Firestore. Share the price list from Stock. Customers can also order by chat from the shared number without an install.
6. In the customer app, sign in with Google or register and verify an email. Submit name and mobile. The merchant verifies the number in person or by contacting the saved number and checking the associated email under **More → Customers & approvals**. A phone number alone grants no account access. Rejected requests can be corrected. To change a verified link, the owner must verify both accounts and update the customer UID and request state together using trusted console access. Never link an account based solely on an incoming message.

## Selling

- Use **Bill** to search and select products. Pick 100 g, 250 g, 500 g, 1 kg, custom grams or whole pieces. Tap the basket bar. Select a verified customer by phone or register a walk-in customer. A guest bill has no wallet. Choose POS for immediate billing. Choose WhatsApp or Phone to register a manual order for later completion.
- Customer orders only submit quantities, a payment preference and the approved account. Stock is not reserved until payment. Under **Orders**, accept, prepare and bill an order or reject/cancel it with a reason. Pending orders never grant points. To correct a submitted quantity, cancel with a reason and enter the corrected order.
- Review the **final** quote before taking money. Confirm actual credit in the merchant bank app for UPI. A screenshot, QR scan or customer's own message cannot authorize a payment. Only confirm money received once. Use the share action for a digital receipt. WhatsApp messages are prepared locally and require a person to send them.
- After a network interruption reconnect, review **More → Bills & refunds** and resume the original checkout. The same checkout reference cannot issue a second invoice. For an interrupted walk-in, recovery checks the old ID or marks it unusable. Confirm the bank and cash state before collecting again. Do not clear app storage during reconciliation.
- A refund or void reverses the whole payment and all stock, reward and summary changes once. Return money manually first and verify the returned goods. Record any unsellable returns as waste. If later bills have spent a welcome credit, unwind their redemptions before reversing the first bill. A cancelled unbilled order needs no stock restoration. There are no partial refunds or remote bank transfers.

## Business rules

All money and balances are integer hundredths. One point equals ₹1. For a 1,000-point credit the stored value is 100000. Quantities use grams or pieces. Rates are per kilogram, per 100 g or per piece. Item totals round to the nearest paise. The reward ceiling rounds down to avoid exceeding 25%. A manual additional discount is applied after the reward. The payable amount must be positive.

The first qualifying paid bill grants the configured welcome credit once. The following ₹200 and ₹400 bills use 50 and 100 points, leaving 950 and 850. A disabled program suspends earning and redemption. The first-purchase promotion is not retroactive. Expiry applies to the whole welcome wallet through its expiry day in India, including later adjustments. New settings apply to future grants. Expired credit is nonspendable immediately and is reconciled on the next wallet operation. An expired redemption refund does not extend a past promotion. Adjustments require a reason. No cash-out or transfers.

Sales, cash and UPI are amounts actually collected. Profit is collected revenue less recorded cost of goods sold less operating expenses, including stock written off. Purchase receipts are tracked separately. Inventory additions update the weighted unit cost. Editing the cost revalues current stock. The invoice stores a private cost snapshot. Returns reverse the original sales period and restore inventory at the original cost basis. A physical count is a stock correction, not a waste entry. Use Damaged, Expired or Waste to recognize the loss. Do not enter the same wastage again as a cash expense. Expenses allow past business dates. Reporting uses Indian calendar days and Monday week starts. Keep automatic device time enabled.

Reports cover the current day, week, month or year to date. Product ranking uses gross line sales before bill-level discounts. Customer ranking totals are net of discounts. Stock is a current snapshot. Repeat customers have multiple paid bills in the selected period. CSV supports Tamil and spreadsheet-safe text. PDF uses the built-in Latin font and replaces non-ASCII characters, so use CSV for Tamil descriptions. Exports contain private customer data. Share only with authorized recipients.

## Build and publish

Use Flutter 3.50.4, Dart 3.14.4, Android Studio with Android SDK platform 37, the Flutter NDK and the checked-in Gradle wrapper. The build targets API 36 with a minimum of 24. For tests install Node and run `npm.cmd ci --ignore-scripts` in this directory. Firebase emulators use Java 21 or later. See [Firebase and security setup](FIREBASE.md).

On this Windows workstation, in this folder, run the following in PowerShell.

```powershell
powershell.exe -NoProfile -ExecutionPolicy RemoteSigned -File .\scripts\release.ps1
```

That script uses the local Flutter installation when present or Flutter on PATH. It loads the upload password via Windows DPAPI for the signing session, builds both formats and copies them to `dist`. On other systems set GREENSTAR_STORE to the absolute PKCS12 path and GREENSTAR_PASSWORD from a local secret store. Use the same signing alias `greenstar` and run the following for each flavor, replacing admin with customer where appropriate.

```text
flutter pub get
flutter build apk --flavor admin --release --dart-define-from-file=config/admin.json
flutter build appbundle --flavor admin --release --dart-define-from-file=config/admin.json
```

**Protect the signing files.** The generated Green Star upload key and its Windows-account-protected password are in `.signing`, excluded from the source archive. Keep an encrypted offline backup of the original key and a recoverable password in the owner's password manager. DPAPI data alone is not portable. Only run `scripts/signing.ps1` to create a key for a brand-new app. Existing APKs require their original signing certificate for direct updates.

Create separate Play Console entries. Increment the version code in pubspec.yaml for future uploads. Use internal testing first, complete the store's privacy, account deletion and data safety requirements, then submit each AAB. Register **Google Play App Signing** SHA-1 and SHA-256 fingerprints in the corresponding Firebase Android registration as well as the local upload fingerprints. Confirm Google sign-in from the Play-installed copy. Keep admin distribution private. No store listing or publication is performed by the build.

## Verification

```text
dart analyze lib test integration_test
flutter test
npx firebase emulators:exec --project demo-greenstar --only firestore "node --test rules/test.mjs"
npx firebase emulators:start --project demo-greenstar --only auth,firestore
```

While the last command runs, use an Android emulator in a second terminal. Test mode explicitly selects the demo project and connects to the host using 10.0.2.2. Never use emulator flags for a release.

```text
flutter test integration_test/checkout_test.dart -d emulator-5554 --flavor admin --dart-define=EMULATOR=true
```

The device test registers test users, verifies their test emails through the emulator, checks an existing customer link, places an app order, verifies the payment gate, completes cash and UPI checkouts, retries a payment, checks points, stock and net profit, and tests both reversal paths. For operational acceptance, check the actual merchant QR recipient, WhatsApp destination, Google account selection, printed figures and cash reconciliation with the owner.
