# Firebase operations

Project `greenstar-vegetable6` uses a single default Standard Cloud Firestore database in `asia-south1`, [Mumbai](https://firebase.google.com/docs/firestore/locations). The console is managed by greenstarvegetable6@gmail.com. Both client registrations are in the same project.

| Flavor | Android registration | Firebase App ID |
| --- | --- | --- |
| admin | in.greenstarvegetable.admin | 1:475345870162:android:8584e6402b0c6d2dabae8b |
| customer | in.greenstarvegetable.customer | 1:475345870162:android:a74fbd24753eae5babae8b |

## Configuration and recovery

1. Use [Project settings](https://console.firebase.google.com/project/greenstar-vegetable6/settings/general/) to check the package IDs and both SHA fingerprints. Google and Email/Password must be enabled under [Authentication](https://console.firebase.google.com/project/greenstar-vegetable6/authentication/providers). Do not enable mobile OTP, billing, free trials, Google Analytics, storage or functions for these apps.
2. The build consumes `config/admin.json` and `config/customer.json` via dart-define. Each contains only client identifiers. To rebuild these files download the public Android google-services.json for each app and run `node scripts/config.cjs admin path-to-file` or `node scripts/config.cjs customer path-to-file`. Use the matching OAuth web client from the same project. See [Flutter setup](https://firebase.google.com/docs/flutter/setup) and [Google sign-in](https://firebase.google.com/docs/auth/flutter/federated-auth). No service account, OAuth client secret, refresh token or signing password belongs in the application or repository.
3. Verify the administrator by email and UID in the [Auth users table](https://console.firebase.google.com/project/greenstar-vegetable6/authentication/users). A trusted console owner manages `admins/{uid}` with `enabled` as a boolean. No client may grant roles. The merchant record is provisioned for the requested email. Signing into the CLI alone does not verify an app account. First Google sign-in or the Firebase email verification flow must prove account ownership.
4. For a replacement administrator, first create and verify the Firebase Auth user and check their email and UID. Add a fresh role document for the exact Auth UID in the console only. Revoke access by setting enabled to false, disabling their Auth account and revoking sessions. Keep device screen locks enabled and remotely wipe a lost shop phone. Local caches can persist after logout. Never share the merchant account.
5. To redeploy rules, first run the emulator tests in README.md. Then run `npx firebase deploy --only firestore --project greenstar-vegetable6` from this folder while signed in to the owning account. Check index status before testing multi-field queries. Keep the rules under source control. New collections are denied unless explicitly allowed. Emulator tests use an isolated demo project, separate from the default deployment target.
6. For a separate business create a new project without billing, a default native Standard database and two Android registrations. Choose the region carefully because it cannot be changed in place. Deploy rules before onboarding, set the project alias, rebuild both public configs and set the merchant login hint in main.dart. Save shop settings from the admin app. Do not reuse production customer or payment records in tests.

## Collections

| Document | Purpose and access |
| --- | --- |
| admins/{uid} | Owner-managed enabled flag. Verified users can get their own role only. |
| link_requests/{uid} | Verified user's name, Auth email, phone and server time. Admin accepts or rejects. A customer cannot approve their own link. |
| customers/{phone} | Canonical ten-digit mobile, registration time, UID, active flag and purchase totals. Only the linked active UID can read its own record. |
| products/{id} | Signed-in catalog with English/Tamil names, embedded category, image key, price, unit, stock, low threshold and publication flags. No costs. |
| inventory/{id} | Private current weighted purchase rate. |
| stock_transactions/{movement} | Immutable adjustments, acquisitions, sales, returns and spoilage. Invoice lines have deterministic movement IDs. |
| orders/{id} | Pending quantities and payment preference. Only an admin can transition the order. Billed orders use the same invoice ID. |
| invoices/{id} | Customer-visible receipt with immutable quantities and historical sale prices. A status reversal needs a matching payment reversal. |
| sales/{id} | Private basis for each item, summary deltas, cashier UID. |
| payments/{id} | Amount, timestamp, cashier UID and payment type. Reversal records have a reason and server timestamp. |
| reward_wallets/{phone} | Available, earned and redeemed hundredths of a point, purchases, welcome flag and optional expiry. |
| reward_transactions/{id} | Append-only invoice-linked credits, redemptions, adjustments and reversals. |
| expenses/{id} | Cash outlay with category, Indian business date, description and recorded time. |
| daily_reports/{YYYY-MM-DD} | Per-day increments for net collections, discounts, costs and expenses. |
| business_settings/shop | Customer-readable shop contact, UPI ID, open flag, offer and reward policy. Do not store private data here. |
| audit_logs/{id}, voids/{id} | Append-only sensitive action records and abandoned checkout IDs. |

## Security and operating limits

- Only verified users see the catalog. Customer order writes have strict allowed fields, one to twelve quantity lines, server time, an approved active customer, open shop and valid payment preference. These are requests. They never charge a wallet, reserve inventory or set a price. Unavailable or duplicate products must be rejected before billing. Private queries must constrain customer to the linked phone. Only administrators can see other customers, purchase rates and business reports.
- The counter reads current prices, cost basis, customer status, settings, wallet and stock in a [Firestore transaction](https://firebase.google.com/docs/firestore/manage-data/transactions). A changed quote stops collection. The sale commits the private cost basis, stock deltas, receipt, payment, wallet, ledger, order, daily totals and audit together. Numeric constraints reject negative stock or balances. The [server rules](https://firebase.google.com/docs/firestore/security/rules-conditions) use getAfter for matching invoice/payment amounts and status and enforce a 25 percent maximum. The same ID cannot replay a sale. Private records do not grant customer write access.
- Authorized cashiers remain trusted operators. Firestore rules cannot independently recompute every arbitrary product line, evaluate revenue accounting across history or prove a bank credit. A malicious administrator with a modified client can still alter some private records. Review bank statements and reconcile stock, bills and audit records. Independent settlement, automatic payment verification, anti-abuse rate limits or tamper-resistant administrator auditing need a trusted backend. None was enabled. Local low-stock alerts operate in the app. Automatic FCM campaigns, scheduled tasks, paid APIs, location tracking and service account keys are absent.
- The [Spark plan](https://firebase.google.com/docs/projects/billing/firebase-pricing-plans) has no linked paid backend here. The [standard free Firestore quota](https://firebase.google.com/docs/firestore/quotas) covers one database, 1 GiB stored, 50,000 reads, 20,000 writes and 20,000 deletes daily, and 10 GiB outgoing per month. Daily limits reset around midnight Pacific time. Check actual console usage and Auth sending limits. Reads during rule evaluation, transaction retries and listener reconnections can count. Do not enable Blaze to resolve a quota error without a business decision.
- Android caches previously read Firestore data. Admin authorization and final settlement require connectivity. Customer order writes may queue until connected. An unsent order is not a sale. History views load in groups of 20. Detailed reports fetch matching records in batches of 200 and should be generated on demand. The dashboard reads daily sums, current catalog stock, order/customer counts and positive wallets to exclude expired balances. Detailed yearly reports and long-lived listeners can consume a small shop's quota. Export reports privately and retain them per business requirements. Reports are not a complete database backup.
