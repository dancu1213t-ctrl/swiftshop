# Customer rewards and profile update

New completions earn 3 points per delivery, 4 per courier order and 5 per SwiftRide. Cancelled/pending services earn nothing. Awards are server triggers with unique order/ride ledger keys. Previously granted placement points remain unchanged and prevent duplicate completion awards. There is no historical points backfill.

All account-linked completed deliveries, courier orders and rides count toward shopper levels: Bronze at 0–6, Gold at 7–39, Premium at 40+. The summary is calculated by the database, not local storage or a client-provided total. Existing completed services count toward levels.

Milestones are cumulative, once per account per milestone, matching the previous milestone model; redemption does not deduct points. New prize IDs keep old saved/requested claims distinct. 100: a latte from any store; 200: meal plus drink; 300: meal for two sponsored by SwiftShop; 400: BZ$150 shopping goods; 700: BZ$200 shopping goods. Daily spin outcomes remain unchanged. Goods and food rewards use the existing redemption request/fulfillment flow; they do not automatically credit a wallet or place a store order.

Prize definitions and minimum points are server-owned. Authenticated verified customers can save/request only earned rewards via the new RPC. Repeated requests do not duplicate a redemption or re-open the WhatsApp handoff. Old saved rewards retain their original names and can still be requested; no new legacy claims are opened. Owner/admin review remains available.

Verification: `test-customer-rewards.cjs` covers UI definitions, tier boundaries, single submission, failure/retry and RPC wiring. `sql/test-customer-rewards-v2.sql` invokes the actual award trigger functions on temporary inputs referencing existing parent IDs, with all ledger/profile/redemption writes rolled back. Real order/ride statuses are never changed and no emails/push notifications are enqueued by that test. Checks cover 3/4/5 completion awards, cancellations, retries, threshold rejection, guest denial and exactly one redemption. Run `tools/check-customer-journey.cjs` for the customer release gate.

Physical phone performance, real payments and reward fulfillment are not simulated by these tests.
