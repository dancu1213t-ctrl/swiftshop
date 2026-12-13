# SwiftShop order receipts

Customer Delivery and Courier orders create one private receipt job only when their phase changes to delivered. No email is sent when an order is placed, accepted, prepared or cancelled. In-app notifications handle those stages. This does not backfill old orders, change order totals, send promotions, or send to an email supplied in an order snapshot. The recipient is the verified email on the purchasing account. Gift orders still email the purchaser. SwiftRide uses a separate trip system and is not included in this store-order integration.

## Design and status

The table-based HTML template uses a black/orange header, a small animated GIF, item/store details, saved order total, supported fee breakdown, payment label, and an authenticated View order link. A text version is included. The first GIF frame remains meaningful where motion is unsupported. All customer-controlled strings are escaped. Receipts never claim that a cash or bank-transfer payment has cleared merely because that method was selected. SwiftPay reservations are described as reserved, not paid. Unknown invoice totals remain 'To confirm'.

## Configuration

Uses existing server secrets RESEND_API_KEY, SWIFT_EMAIL_FROM, and DELIVERY_PUSH_WORKER_SECRET. Optional SWIFT_RECEIPT_FROM overrides the sender (it must use a Resend-verified sending domain). Set SWIFT_RECEIPTS_DISABLED=true to pause processing while keeping jobs queued. Never place keys in GitHub or frontend code.

The minute scheduler authenticates using the existing Vault delivery_push_worker_secret. Queue access and claim execution are service-role only. The Edge Function independently authenticates scheduled requests and administrator requests, so gateway JWT verification is intentionally disabled for this worker-secret endpoint. Unauthenticated requests cannot send or inspect email.

The admin portal has an owner-only Order receipts page. Preview uses clearly identified sample data. Send preview targets only the signed-in administrator's verified address. Health shows queue status without revealing customers' email addresses.

## Retries and delivery

Up to five attempts, a claim lease, frozen email payload, and a stable Resend idempotency key prevent normal duplicate retries. Ambiguous failures stop for review after 23 hours, within Resend's 24-hour idempotency window. Never manually resend a review job without checking the provider history first. Sent means Resend accepted it, not proof of Gmail inbox placement. Resend's dashboard is the delivery/bounce/complaint source of truth. No fake customer order was created for tests.

Receipts are separate from marketing opt-outs. Keep them strictly transactional. Investigate hard bounces and complaints in Resend and correct account emails before retrying; do not send a receipt to an unverified replacement address.

## Domain setup

Verify the exact From domain in Resend. Add the SPF and DKIM records Resend provides at your DNS host. Do not create a second SPF record for the same hostname. The missing DMARC TXT record was added in Squarespace: _dmarc = v=DMARC1; p=none;. Public DNS confirmed it on December 12, 2026. Existing Resend DKIM and return-path records on auth.swiftshopow.com were preserved. Verify alignment in a Gmail test via Show original. Only tighten the policy after all legitimate senders are authenticated. Inbox placement cannot be guaranteed.

Resend Free currently includes 3,000 monthly and 100 daily emails; other emails on the account also count. No paid plan, auto-upgrade or financial setting was changed.

## Verification

Run node test-order-receipts.mjs and node --experimental-vm-modules tools/check-ui.cjs. Queue trigger/idempotency/verified-recipient/ACL tests ran in a rolled-back database transaction. The optional animation builder uses Python with Pillow installed (python -m pip install Pillow); the committed GIF needs no runtime Python dependency. The preview is synthetic, not an actual purchase.
