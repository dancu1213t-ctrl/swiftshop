# Customer polish, favourite stores and SwiftPay top-ups

Prizes and reward amounts are unchanged.

Customers can save stores using separate accessible heart controls and open Saved stores. Favourites sync using their authenticated account; guest users are asked to sign in. Store artwork stays contained within safe screen areas. Close icons use centred SVGs and circular controls. Native touch momentum remains in charge of horizontal shelves.

Add funds uploads a private JPG/PNG/WebP bank screenshot (maximum 5 MB), transfer reference and amount. Requests are bound to the signed-in wallet, not the editable contact number. Submission does not change balances. Customers see pending/approved/rejected requests and may continue to WhatsApp with the saved request reference; WhatsApp does not receive the private screenshot automatically.

Owner workflow: /admin -> SwiftPay top-ups -> View transfer screenshot -> verify the actual bank transfer -> check confirmation -> Approve & add funds. Reject requires a note and never credits a wallet. Approval locks the request and account, calls the existing audited balance-adjustment function, and records the same request UUID in the ledger; a repeat approval does not credit again.

Top-up alert emails are queued transactionally to cuyazir@gmail.com and processed every minute. The sender uses the existing configured email service. Retry keys prevent repeated provider sends within the retry window. The provider accepted one labelled setup email; inbox placement is not certified.

Verification: script parsing, share regressions, store location identity, startup/overlay lifecycle, product-sheet and checkout resilience, Add funds navigation, receipt-upload retry and double-tap tests, favourite-store persistence/error/sign-out tests. Database rollback tests verified no submission credit, missing-proof rejection, owner-only approval, exactly one credit/audit entry, rejection behavior and RLS isolation for receipts/requests/favourites. All financial test changes were rolled back. No real bank payment or committed test credit was used. Physical-device feel and actual customer-bank-transfer review remain manual checks.

## Homepage placement follow-up

Store hearts now use the existing store-banner Save control. The home directory contains no heart buttons or Saved stores shortcut. Saved stores is in Profile and uses the same authenticated records. The page width is contained and outer overscroll is disabled while ordinary vertical scrolling and native horizontal shelf momentum remain available. A compact Shop local picks rail groups up to four real products per store, reuses cached catalogue metadata and bounded product-photo reads, and uses the existing product details/options/cart validation. Only actual previous prices generate discount badges. No mock products or fabricated ratings, delivery discounts or savings are added.
