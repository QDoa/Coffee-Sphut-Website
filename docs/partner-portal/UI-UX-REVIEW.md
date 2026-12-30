# Partner Portal v1 — UI/UX Review

**Reviewed:** `docs/partner-portal/designs/` (Pass 1: 136 screens · Pass 2: 150 HTML/PNG screens)  
**Reference:** [PRD v1](PRD-v1.md) · [Design README](designs/README.md) · [Components & Tokens](designs/00-start-here/S-Components.html)  
**Date:** 15 Nov 2026 (Updated after Pass 2)

---

## Pass 2 Status (Verified)

A second-pass review of the updated [`docs/partner-portal/designs/`](designs/) (**150 HTML screens**) confirmed that nearly all Pass 1 UI/UX, copy, and accessibility items have been resolved:

- **Automated HTML checks (all 150 files):** `0` broken links, `0` cross-device links (`D-*`/`A-D-*` ↔ `M-*`/`A-M-*`), `0` malformed `aria-label` strings, `0` dashed-blue spec boxes inside UI frames, and `0` undersized controls (`min-height` 25–43px).
- **Accessibility fixes verified:** Desktop auth screens in [01-sign-in-and-claim](designs/01-sign-in-and-claim/) now include `<a class="skip" href="#main">` and `<main id="main">`; [M-EditHours.html](designs/02-owner/M-EditHours.html) and [D-EditHours.html](designs/02-owner/D-EditHours.html) use day-qualified `aria-label`s (e.g., `Monday opening time: 7:30 am`).
- **Visual & flow fixes verified:**
  - [A-D-Claim.png](designs/04-admin/A-D-Claim.png): `Check` column (`✓ Match`, `✕ Different`) no longer clips.
  - [A-M-Queue.png](designs/04-admin/A-M-Queue.png): Tabs trimmed to `Claims (3)` and `Café edits (5)`, fitting cleanly at `360px`.
  - [A-D-EditConflict.png](designs/04-admin/A-D-EditConflict.png): Added 3-way conflict resolution screen (`WHEN IBRAHIM STARTED EDITING` / `LIVE LISTING NOW` / `IBRAHIM PROPOSES`) with `Approve all changes` disabled until resolved.
  - [D-Cafe.png](designs/02-owner/D-Cafe.png) & [M-CafePending.png](designs/02-owner/M-CafePending.png): Added `Description` card; pending view keeps `LIVE IN THE APP NOW` sections visible below the pending banner.
  - [M-Overview.png](designs/02-owner/M-Overview.png): Replaced contradictory checklist state with per-café onboarding (`Get your stamp cards working · 1 of 3 cafés ready`).
  - [M-Edit.png](designs/02-owner/M-Edit.png), [M-EditDetails.html](designs/02-owner/M-EditDetails.html), [D-EditDetails.html](designs/02-owner/D-EditDetails.html): Unified into 4 edit sections, warm `#F6E7DA` info banner, and matching `167 / 500` character count (`167` characters).
  - [D-StUploads.png](designs/03-states/D-StUploads.png): `Send for review` disabled while photos are uploading (`62%`) or failed (`Photo 7 didn't upload`), with `Retry` and `Remove from this edit`.
  - [M-MemberOptions.png](designs/02-owner/M-MemberOptions.png) & [M-MemberEdit.png](designs/02-owner/M-MemberEdit.png): Added team member action sheet and role/café assignment editor.
  - [M-ClaimSearch.png](designs/01-sign-in-and-claim/M-ClaimSearch.png) & [M-ClaimPhoneMatch.png](designs/01-sign-in-and-claim/M-ClaimPhoneMatch.png): Separated `Claim under review` from `Already claimed` and added the dedicated phone-match confirmation screen.
  - [M-CounterCard.png](designs/02-owner/M-CounterCard.png), [D-StRewardsEmpty.png](designs/03-states/D-StRewardsEmpty.png), [D-Rewards.png](designs/02-owner/D-Rewards.png): Added `or visit coffeesphut.com/get` and masked `Café code` (`••••••` + `Show`), fixed Lagos time (WAT) & QR scan copy, corrected pagination to `Showing 1–50 of 187`, and added a `Café unknown (before Nov 2026)` row.
  - [E-ClaimRejected.png](designs/05-emails/E-ClaimRejected.png), [E-EditApproved.png](designs/05-emails/E-EditApproved.png), [E-EditRejected.html](designs/05-emails/E-EditRejected.html): Fixed subject café mismatch and added plain-text fallback URLs.

### Remaining Minor Polish
1. **README route typo:** [designs/README.md](designs/README.md#L153) lists `Admin · edit detail, before/after` as `/partner/cafes/[id]/edit` instead of `/admin/partner-queue/[id]`.
2. **Edit footer CTA wording (minor):** In [M-Edit.png](designs/02-owner/M-Edit.png), the sticky footer reads `2 sections changed · 1 photo uploading, 1 failed` with an enabled `Review and send` CTA (which leads to the review screen where `Send for review` is disabled until uploads resolve). Labelling it `Review changes` when uploads are not ready would set expectations slightly more clearly.

---

## Pass 1 Summary & Detailed Findings (Baseline)

The Phase 1 design system and screen coverage are strong: warm parchment/ivory surfaces, `Fraunces` + `Geist` + `Geist Mono` hierarchy, AA contrast pairs, clear status pills, and disciplined v1 scope. The recommendations below focus on fixing visual clipping, closing missing UI flows, improving mobile touch ergonomics, and polishing copy/accessibility consistency before Phase 3 implementation.

---

## 1. Visual Clipping & Layout Breakage

1. **Admin Claim Comparison Table Clips on Desktop**
   - **Where:** [A-D-Claim.html](designs/04-admin/A-D-Claim.html) ([screenshot](designs/04-admin/A-D-Claim.png))
   - **Issue:** The `Claimant says` vs. `On file for this café` table sets `min-width: 640px` inside a left column that is ~584px wide at `1280px`, cutting off the right-most `Check` column (`Chec`, `✓ M`, `✕ D`).
   - **Improvement:** Remove the fixed `min-width: 640px` or use a responsive 3-column layout / stacked comparison rows so the `Match` and `Different` badges stay fully visible without horizontal clipping.

2. **Admin Queue Mobile Tabs Overflow at 360px**
   - **Where:** [A-M-Queue.html](designs/04-admin/A-M-Queue.html) ([screenshot](designs/04-admin/A-M-Queue.png))
   - **Issue:** The third tab (`New cafés / removals`) clips off the right edge (`New cafés`).
   - **Improvement:** Since adding/removing cafés in v1 is handled via `"Message the team"` (PRD open item `O-3`), drop the third tab for v1, or make the tab strip horizontally scrollable with padding/fade indicators.

3. **Incomplete Pending Café View**
   - **Where:** [M-CafePending.html](designs/02-owner/M-CafePending.html), [D-CafePending.html](designs/02-owner/D-CafePending.html)
   - **Issue:** When an edit is pending, the screen only shows the yellow pending banner and the Opening hours card, hiding Photos, Contact, Amenities, and Drink prices.
   - **Improvement:** Keep the full live café preview ([M-Cafe.html](designs/02-owner/M-Cafe.html) / [D-Cafe.html](designs/02-owner/D-Cafe.html)) visible below the pending banner so owners can still reference their live listing and Counter Card while waiting for review.

---

## 2. Information Architecture & Missing Flows

1. **Café Description Missing from Read-Only Café Page**
   - **Where:** [M-Cafe.html](designs/02-owner/M-Cafe.html), [D-Cafe.html](designs/02-owner/D-Cafe.html)
   - **Issue:** Owners can edit the 500-character description in [D-EditDetails.html](designs/02-owner/D-EditDetails.html), and it appears in [D-History.html](designs/02-owner/D-History.html), but it is omitted from `"What customers see in the app"` on the Café page.
   - **Improvement:** Add a Description card (with an `Edit` link) on the Café page so owners can verify their live description.

2. **Missing Team Member Role / Café Assignment Editor**
   - **Where:** [M-Team.html](designs/02-owner/M-Team.html), [D-Team.html](designs/02-owner/D-Team.html)
   - **Issue:** Clicking `...` on a team member jumps straight to [D-StRemove.html](designs/03-states/D-StRemove.html) (Remove member). There is no UI for changing an existing member's role (Owner ↔ Manager) or editing which cafés a Manager can access (`V1-09`).
   - **Improvement:** Add an action menu / bottom sheet with **"Change role or cafés"** and **"Remove from team"**.

3. **Inconsistent Edit Section Grouping (Mobile vs. Desktop)**
   - **Where:** [M-Edit.html](designs/02-owner/M-Edit.html) vs. [D-Edit.html](designs/02-owner/D-Edit.html) & [M-EditDetails.html](designs/02-owner/M-EditDetails.html)
   - **Issue:** Mobile `M-Edit.html` lists 5 rows (splitting `Amenities & description` and `Contact details`), while Desktop `D-Edit.html` and `M-EditDetails.html` combine them into 4 sections (`Amenities & contact`).
   - **Improvement:** Align both mobile and desktop to the same 4 sections (or 5) so navigation and section counts match across devices.

4. **Guard `"Review and send"` While Photos Are Uploading or Failed**
   - **Where:** [D-EditPhotos.html](designs/02-owner/D-EditPhotos.html), [D-StOffline.html](designs/03-states/D-StOffline.html)
   - **Issue:** `"Review and send"` remains an active primary CTA even when photos are mid-upload (`62%`) or failed (`Upload failed`), or when the device is offline.
   - **Improvement:** Disable `"Review and send"` until active uploads finish and failed uploads are retried or removed, with a short inline note explaining why.

5. **Phone-Match Claim Confirmation State**
   - **Where:** [M-ClaimCall.html](designs/01-sign-in-and-claim/M-ClaimCall.html), [D-ClaimCall.html](designs/01-sign-in-and-claim/D-ClaimCall.html)
   - **Issue:** Both *phone match* and *no match* land on *"Your email and phone don't match the details we have"*, even though the admin queue distinguishes `Phone matches · call to confirm` from `No match · call the café`.
   - **Improvement:** Add a tailored confirmation copy variant for phone matches (*"We'll call your number on file to confirm"*).

6. **Pending Claim Badge in Café Search**
   - **Where:** [M-ClaimSearch.html](designs/01-sign-in-and-claim/M-ClaimSearch.html), [D-ClaimSearch.html](designs/01-sign-in-and-claim/D-ClaimSearch.html)
   - **Issue:** Search results only show `"Already claimed"`. Because only one pending claim per café is allowed (`V1-02`), a café with a claim under review needs a distinct state.
   - **Improvement:** Add a `"Claim under review"` badge alongside `"Already claimed"`.

7. **Unconnected Interactive Triggers in Mockups**
   - **Where:** [M-EditPhotos.html](designs/02-owner/M-EditPhotos.html) → [M-PhotoOptions.html](designs/02-owner/M-PhotoOptions.html); [M-Rewards.html](designs/02-owner/M-Rewards.html) (`Custom`) → [M-RewardsDates.html](designs/02-owner/M-RewardsDates.html); [A-M-Partner.html](designs/04-admin/A-M-Partner.html) (switches) → [A-M-FeatureConfirm.html](designs/04-admin/A-M-FeatureConfirm.html); [M-History.html](designs/02-owner/M-History.html) (`Withdraw`) → [M-WithdrawConfirm.html](designs/02-owner/M-WithdrawConfirm.html).
   - **Improvement:** Wire these static links/buttons in the prototype and ensure `M-PhotoOptions.html` `Back` goes to `M-EditPhotos.html` (currently `M-Edit.html`), and `M-RevokeConfirm.html` / `M-StRemove.html` `Back` goes to `M-Team.html` (currently `M-More.html`). Also fix desktop screens ([D-SignIn.html](designs/01-sign-in-and-claim/D-SignIn.html), [D-Claim.html](designs/01-sign-in-and-claim/D-Claim.html), [D-Overview.html](designs/02-owner/D-Overview.html), [A-D-Claim.html](designs/04-admin/A-D-Claim.html), [A-D-Edit.html](designs/04-admin/A-D-Edit.html)) that link to `M-*` / `A-M-*` mobile pages.

---

## 3. Mobile Ergonomics & Touch Targets

1. **Controls Under 44px Minimum Target Size**
   - **Where:** Multiple screens ([S-Components.html](designs/00-start-here/S-Components.html))
   - **Issue:** While [README.md](designs/README.md) specifies at least `44px` for every control, several interactive targets are `30px–40px` tall:
     - Photo upload `Retry` button (`30px` on mobile)
     - Reject reason chips (`36px` in [A-M-Reject.html](designs/04-admin/A-M-Reject.html))
     - Secondary pill buttons (`Edit`, `Resend`, `Revoke` at `40px`)
     - Segmented period controls (`This week` / `Last 4 weeks` / `Custom` at `40px`)
     - Toggle switches (`32px` tall)
     - Icon-only buttons (`40×40px` `...` menu and Sign out; `32×32px` toast dismiss)
   - **Improvement:** Increase button heights or touch hit-areas to at least `44px` for reliable one-handed use on Android.

2. **Separate Spec Notes from UI Mockups**
   - **Where:** [D-EditHours.html](designs/02-owner/D-EditHours.html), [A-D-Queue.html](designs/04-admin/A-D-Queue.html) vs. [M-Edit.html](designs/02-owner/M-Edit.html)
   - **Issue:** Blue dashed callouts (`#EEF3FF`) are used for internal engineering notes in `D-EditHours` and `A-D-Queue`, but the same styling is used for user-facing info in `M-Edit.html` (*"Name, address, map pin and stamp card stay with the Coffee Sphut team in v1"*).
   - **Improvement:** Style user-facing info banners with the warm tint token (`#F6E7DA`) and move developer spec notes outside the screen frame.

---

## 4. Copy & State Consistency Polish

1. **Align Counter Card & Empty-State Stamp Copy**
   - **Where:** [M-OverviewFirstDay.html](designs/02-owner/M-OverviewFirstDay.html), [D-OverviewFirstDay.html](designs/02-owner/D-OverviewFirstDay.html), [M-StRewardsEmpty.html](designs/03-states/M-StRewardsEmpty.html), [D-StRewardsEmpty.html](designs/03-states/D-StRewardsEmpty.html)
   - **Issue:** These screens say *"as soon as a customer scans your counter card and collects one"*, whereas the counter card ([P-A6-Card.png](designs/06-counter-card/P-A6-Card.png)) explains that customers scan the card to **get the app**, then **show their QR at the counter** to collect stamps.
   - **Improvement:** Update portal empty-state copy to *"when you scan a customer's app QR at the counter"* so owners and baristas have an accurate mental model.

2. **Overview Checklist vs. Weekly Metrics Contradiction**
   - **Where:** [M-Overview.html](designs/02-owner/M-Overview.html), [D-Overview.html](designs/02-owner/D-Overview.html), [M-OverviewFirstDay.html](designs/02-owner/M-OverviewFirstDay.html)
   - **Issue:**
     - `M/D-Overview` shows `4` free drinks redeemed this week while Step 4 (`First free drink redeemed`) is still marked `Not yet`.
     - `M/D-OverviewFirstDay` shows Step 2 (`Stamp card is live`) as not done, yet `"Get counter card"` links to the live counter card ([M-CounterCard.html](designs/02-owner/M-CounterCard.html)) instead of [M-CounterCardNone.html](designs/02-owner/M-CounterCardNone.html).
   - **Improvement:** Mark Step 4 as `Done` when redemptions > 0 (or set sample redemptions to `0` for the 2-of-4 state), and route `"Get counter card"` to `CounterCardNone` when no stamp code exists.

3. **Targeted Copy & Math Fixes**
   - **[D-StRewardsEmpty.html](designs/03-states/D-StRewardsEmpty.html):** Page subtitle under `Rewards` reads `"Nothing to export yet."` instead of `"Stamps and free drinks at your cafés. Times are Lagos time (WAT)."`
   - **[M-Rewards.html](designs/02-owner/M-Rewards.html) / [D-Rewards.html](designs/02-owner/D-Rewards.html):** Pagination shows `1–50 of 193` while `172 stamps + 15 redemptions = 187`. Also add a sample row showing `"Café unknown (before Nov 2026)"` to match the footnote.
   - **[E-ClaimRejected.html](designs/05-emails/E-ClaimRejected.html):** Subject references `Bean & Baobab · Lekki Phase 1` while the body references `Kola Street Coffee · Surulere`.
   - **[E-EditApproved.html](designs/05-emails/E-EditApproved.html) / [E-EditRejected.html](designs/05-emails/E-EditRejected.html):** Add the plain-text fallback URL below the primary button per [E-Spec.html](designs/05-emails/E-Spec.html).
   - **[M-EditDetails.html](designs/02-owner/M-EditDetails.html) / [D-EditDetails.html](designs/02-owner/D-EditDetails.html):** Sample description is 167 characters, while counters show `204 / 500` (and `286 characters` on `M-Edit.html`).

---

## 5. Accessibility Quick Wins (for React / shadcn Implementation)

1. **Remove Serialized HTML/SVG from `aria-label`:** In [M-EditDetails.html](designs/02-owner/M-EditDetails.html) and [D-EditDetails.html](designs/02-owner/D-EditDetails.html), the 5 amenity `<input type="checkbox">` elements have escaped `<span><svg>...</svg></span>` markup inside `aria-label`. Omit `aria-label` since the wrapping `<label>` already provides the visible text.
2. **Label Time Pickers & Filter Controls:** Add day-qualified accessible names to the opening/closing time buttons in [M-EditHours.html](designs/02-owner/M-EditHours.html) / [D-EditHours.html](designs/02-owner/D-EditHours.html) (e.g., `"Monday opening time"`), and add `<label>` / `aria-label` attributes to the search and dropdown filters in `Overview`, `History`, `Queue`, and `Partners`.
3. **Radio Grouping & Skip Links:** Add `name` attributes to radio button groups (`Format`, `Role`, `Conflict choice`), use `<fieldset><legend>` for grouped controls, and ensure `<a class="skip" href="#main">` + `<main id="main">` are present on the 17 split-screen desktop auth/claim/state pages.
