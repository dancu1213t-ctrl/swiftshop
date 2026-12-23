# Customer release process

Run `node tools/check-customer-journey.cjs` from the repository root. Install the existing pinned JSDOM test dependency first, as configured in Portal checks. The gate covers real cart mutation and checkout failure/retry behavior using isolated test data; it does not submit production orders or charge customers.

Before publishing, inspect the exact diff and retain the current deployed commit SHA. Publish only the reviewed files on top of current main using a compare-and-swap update. Require Portal checks to pass, then inspect the live store entrance, search, cart and account at phone and desktop sizes. Native packages need their own release validation.

For a regression, use a clean checkout at current main. Run `git revert <release-commit-sha>` for the specific release, resolve any conflicts by inspecting later changes, rerun the customer gate and publish the revert normally. Never force reset main or overwrite unrelated work. Record the revert and the original release SHAs. Frontend rollback does not reverse wallet credits, points or database migrations; database changes require a separate forward fix.

Local page diagnostics are available through `SwiftCustomerVitals.snapshot()`: largest contentful paint, session-window layout shift, and the largest observed interaction duration. The last metric is a debugging signal, not a full percentile INP measurement. No personal data or interaction targets are recorded. Physical-device frame rate and real network behavior still require device measurements.

Release checklist: verify store identity and hours; search a product and store; open a product with options; add once and double-tap; review current prices; recover from a failed checkout without duplicate submission; open tracking and assigned runner rating; save a store; open Profile and order history; reorder with current validation; check top-up failure/retry and admin approval in staging. Do not create live orders just to run a release check.
