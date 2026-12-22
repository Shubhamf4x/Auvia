# Google Play and paid plans

Paid plans are switched on with `PLANS` in `server/wrangler.jsonc`. While it is `off`,
everything is free and the app never contacts Google Play Billing. To set them up from
the start, follow these steps in order.

## 1. Create the app

1. In [Play Console](https://play.google.com/console), create an app with the package
   name `com.auvia.app`.
2. Build the bundle:

   ```powershell
   powershell -ExecutionPolicy Bypass -File tool/release.ps1 -Play
   ```

3. In the app signing settings of the first release, choose to use your own key and
   upload the one in `~/.auvia-signing`. Phones that already have Auvia can then update
   from Google Play, and the Firebase fingerprints stay the same. If Google creates the
   key instead, add its SHA-1 and SHA-256 in Firebase, and its SHA-1 to the Android key
   under [Credentials](https://console.cloud.google.com/apis/credentials?project=auvia-b8fbe),
   or sign-in will fail.
4. Upload `build/app/outputs/bundle/release/app-release.aab` to **Internal testing**.

Personal developer accounts created after 13 November 2023 need a closed test with at
least 12 testers for 14 days in a row before the app can be public.

## 2. Create the products

Prices need a payments profile in Play Console. The product IDs must match exactly.

| Product ID | Type | Price |
|---|---|---|
| `auvia_monthly` | Subscription, one auto-renewing monthly base plan | ₹79 |
| `auvia_yearly` | Subscription, one auto-renewing yearly base plan | ₹499 |
| `auvia_lifetime` | One-time product, not consumable | ₹999 |

Activate each one. Then add an offer to the monthly and the yearly base plan:

- Offer ID `free-trial`
- Eligibility: new customer acquisition, never had any subscription in this app
- One phase: free trial, 7 days

Activate both offers. Google Play then gives each new subscriber one trial, and the app
shows the trial only to people who can still get it.

## 3. Let the server check purchases

1. In [Google Cloud](https://console.cloud.google.com/apis/library/androidpublisher.googleapis.com?project=auvia-b8fbe),
   enable the **Google Play Android Developer API**.
2. Under [Service accounts](https://console.cloud.google.com/iam-admin/serviceaccounts?project=auvia-b8fbe),
   create an account without any role, then create a JSON key for it.
3. In Play Console, open **Users and permissions**, invite the service account's email
   and allow it to view financial data and manage orders and subscriptions for Auvia.
   This can take several hours to start working.
4. Store the key on the server, then delete the downloaded file:

   ```powershell
   cd server; Get-Content "$HOME\Downloads\KEY-FILE.json" -Raw | npx wrangler secret put PLAY_KEY
   ```

## 4. Switch it on

1. In Play Console, add your Google account under **License testing**, so your own
   purchases are free.
2. Set `"PLANS": "on"` in `server/wrangler.jsonc` and run `npx wrangler deploy` in
   `server/`. This applies to every user at once: without a trial or plan, the app stays
   on the plans page after login.
3. Install Auvia from the internal test, buy each plan, and check that **Profile → Auvia
   Pro** shows it. Then cancel it in Google Play and check that it shows an end date.

Google's reviewers cannot buy a plan, so they need a login that already has one. Create an
account in the app, copy its User UID from the Firebase console and store it on the server:

```powershell
cd server; npx wrangler secret put REVIEWER
```

Then enter that login in Play Console under **App content → Sign in details**.

To make everything free again, set it back to `off` and deploy.
