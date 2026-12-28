# SwiftShop fluidity verification

Release: `fluidity20261227`.

## Existing systems retained

The customer application already had native horizontal momentum scrolling, category settling, edge-only back gestures, handle-only product dismissal, swipe cart removal, optional native haptics, reduced-motion settings, safe-area/keyboard handling, per-area catalogue snapshots, progressive product photos and lazy map libraries. Tracking maps already preserve their instances, restrict updates to real GPS samples and stop showing stale positions. Critical checkout and wallet actions already use server confirmation, retry identity and duplicate-submit protection.

Those systems were extended rather than replaced. No framework, dependency, font, colour scheme, screen layout, map provider, payment API, database policy or district rule was changed in this release.

## Changes implemented

- Product photos: bounded least-recently-used memory cache (32 entries and at most 8,388,608 encoded characters), coalesced subtree scans, detached-image observer cleanup, weak references where supported, offline recovery and paused queued loading while the document is hidden. Existing two-request concurrency and six-image batches remain.
- Motion: removed cards are unobserved instead of being retained indefinitely. Button feedback uses interruptible Web Animations instead of forced layout reads. Hidden/reduced-motion legacy carousels stop advancing; feature rotation retains the original DOM nodes instead of cloning them.
- Store favourites: the banner heart responds optimistically; failed saves/removals roll back. Account changes clear pending intentions. Financial actions remain confirmed-only.
- Maps: unchanged visible annotations retain their markers and lines. Viewport changes reuse unchanged features; edits replace only changed features. Repeated identical headings avoid redundant CSS writes. Destroying the layer still removes markers and listeners. Routes, GPS positions and camera ownership were preserved.
- Wallet reads: overlapping refreshes share a cycle with a trailing server read. An obsolete first response is not painted. This reduces duplicate requests while ensuring a caller arriving after a mutation receives a subsequent fresh read. Account isolation is tested.
- QR scanning: expensive canvas/decode work is capped at ten passes per second while frame scheduling remains native. Backgrounding releases the store scanner's camera; resuming scanning requires an explicit tap. Payment lookup and confirmation remain unchanged.
- Viewport updates: resize/scroll bursts are coalesced to one animation frame, with no style write when the height is unchanged.
- Product sheet: the existing handle supports velocity-based dismissal and an eased return to its resting position. Scrolling, horizontal swipes, cancellation, reduced motion and pending cart operations remain protected.

## Controlled before/after measurements

`tools/profile-fluidity.cjs` runs the same workloads against original and modified source. Results are recorded in `before.json` and `after.json`.

| Workload | Before | After |
| --- | ---: | ---: |
| Retained photo-cache entries after 96 distinct photos | 96 | 32 |
| Retained encoded photo characters in that workload | 17,282,112 | 5,760,704 |
| Observer-held detached cards after removing 200 off-screen cards | 200 | 0 |
| Marker creations for 32 features and 30 unchanged map-idle events | 992 | 32 |
| Server reads for 12 overlapping wallet refresh calls | 12 | 2 |
| QR decode passes during a simulated second at 60 frame callbacks/sec | 61 | 11 |
| Viewport style writes for 240 events with unchanged height | 241 | 1 |

These are deterministic workload counts, not physical-device heap, FPS, touch latency, startup timing, CPU or GPU readings. Encoded character counts are not a measurement of actual JavaScript heap allocation. Harness elapsed time is not an application benchmark.

A read-only production database plan for the shared product catalogue returned 206 rows from 807 products in **2.266 ms** (one warm database execution). This excludes the network, authentication and rendering. The plan did not justify adding an index or changing permissions. No database changes were made for this performance release.

## Verification

New regressions cover wallet trailing-read freshness, account switching, map reuse/culling/editing/teardown, viewport batching, detached photos and hidden-page photo loading. Existing favourites tests now assert immediate response and rollback. Product-sheet tests cover a short flick versus a slow drag in addition to pending-add protection.

The customer journey suite covers startup, region switching, store identity, search, product details, cart additions, checkout failure/retry, wallet/top-up interfaces, favourites, rewards, keyboard handling, sponsored controls and navigation. Separate checks cover Runner, Courier, SwiftRide, native lifecycle, location and haptics. The production mobile web bundle is built with the existing lockfile and checked with the existing native script. CI runs the new regressions alongside the existing release checks.

## Remaining limits

- Physical iPhone and budget-Android testing was previously deferred. Device FPS/dropped frames, touch latency, GPU/CPU utilisation, true native cold/warm launch time and long-session heap profiling have not been measured here. Consistent 60 FPS or 120 FPS is not certified.
- The Windows workspace can build the shared production mobile bundle; final signed iOS/Android distribution and physical-device profiling are separate. The web deployment does not itself publish an App Store release.
- The image-cache limit bounds the helper's retained images, not every decoded image currently held by the browser or live DOM. A real-device long-catalogue trace is still needed before introducing list virtualization that could affect scrolling and accessibility.
- Existing active-order/notification polling was retained where reducing it could delay delivery or payment status. No financial results were fabricated, optimistically committed or approved for testing.
- Media source dimensions and backend image transport were not globally migrated. Existing logos, product imagery and integrations remain compatible.
