# Partner Portal v1 — design reference

Static exports of the Phase 1 designs for the partner portal rebuild (Phase 3). Built from [PRD v1](../PRD-v1.md).

- **Source of truth:** the Claude Design canvas “Coffee Sphut Partner Portal v1” (https://claude.ai/artifact/39KjKxTm2gA12X7swmuLfY). Figma copy: https://www.figma.com/design/WqcxaKBn3qjevGsl2DcN38
- **Exported:** 15 Nov 2026. If the canvas changes, these files are out of date until re-exported.
- Every screen has a phone (360 px) and a desktop (1280 px) version, except the cover boards, emails and print files.

## How to use these files

- Each `.html` file is one self-contained screen: open it in a browser, or read it for exact copy, colours, spacing and sizes. Styles are inline; fonts load from Google Fonts (Fraunces, Geist, Geist Mono). Links between screens work, so you can click through flows locally.
- Each `.png` is a screenshot of the same screen.
- Handoff notes for developers sit beside screens on the canvas and are listed at the end of this file; they are not part of the UI.
- These are **design references, not production code.** Build with the repo's stack and conventions (Next.js App Router, shadcn/ui restyled with the tokens below, Tailwind, `AGENTS.md`), not by copying this markup.
- **Sample data is invented:** Bean & Baobab (a chain of 3 Lagos cafés), people, emails (`@example.com`), prices and counts. Placeholders in brackets, like `[WhatsApp number]` and `[sending domain]`, still need real values.
- Grey photo blocks are placeholders for café photos.

## Design decisions baked in

- Stamp card wording everywhere (portal, app, counter card): **“10 stamps = 1 free drink”**, from the café’s threshold. The number isn't always 10: TOP BEANS and Coffee and Co use 6. Captains Cafeteria is 0 on purpose and has no stamp code, so it shows the “no stamp card yet” screens.
- **Counter card is customer-facing.** Its QR opens `coffeesphut.com/get?cafe=<id>` (app or store) with “or visit coffeesphut.com/get” printed underneath. It never carries the café's stamp code. Stamping: the customer shows their app QR → staff scan it with their phone → `/vendor_reward` opens → staff type the café code. The counter-card page shows the code (hidden until revealed) and these staff steps. `/get` still needs building and testing before printing.
- **Onboarding is per café.** Overview shows each café's 4 steps and “1 of 3 cafés ready”. Steps 1 (details checked) and 3 (counter card placed) are confirmed by the owner; 2 (stamp code set) and 4 (first redemption at that café) come from data.
- **Unfinished uploads:** owners can move on to review while photos upload, but “Send for review” stays disabled until every photo has finished or the failed ones are removed. No edit is ever sent with a missing photo.
- **Edit conflicts:** if a live value changed after the owner started editing, the owner chooses which value to keep; reviewers see the original, live and proposed values and must resolve each conflict before “Approve all” unlocks. Approval applies everything in one transaction and stops if the live listing changes again during review.
- Claim search shows “Claim under review” (one pending claim per café) separately from “Already claimed”. Phone-only matches get their own “We'll call you” confirmation.
- Team members have “Change role or cafés” and “Remove from team”. Invitations to existing accounts: sign in → come back to accept; managers see the cafés they're invited to and who invited them.
- All reporting in **Africa/Lagos (WAT)**, weeks start Monday. Errors never render as zero.
- Customers appear only as counts or a short reference (`#a3f9c1`), never names or contact details.
- Opening hours: one format shared with the mobile app — 24-hour local times per day; a close earlier than the open means the next day. Displayed as 12-hour times.
- Adding or removing a café (PRD open item O-3): “Message the team”, no request form in v1.
- Cafés without a stamp code see “Ask the team to set it up”.
- Phone navigation: bottom tabs Overview · Cafés · Rewards · More. Desktop: sidebar Overview · Cafés · Rewards · Team · Settings. Managers don’t see Team.
- Dialogs: bottom sheets on phone, centred dialogs on desktop. Destructive actions always confirm, naming the person or item.

## Tokens

| Token | Value | Use |
| --- | --- | --- |
| primary | `#B40317` | Main buttons, active nav, links |
| primary-dark | `#972527` | Hover / pressed |
| secondary | `#5E2804` | Labels, icons |
| tertiary | `#AD6533` | Chart bars, icon accents (not text) |
| background | `#FCF4E6` | Page |
| surface | `#FFFBF5` | Cards |
| border | `#DFD6C9` | Card borders, dividers |
| control | `#9A8C88` | Input and outline-button borders (3:1) |
| text / text-2 | `#2B1E1D` / `#6E5F5D` | Primary / secondary text |
| success | `#047857` on `#E7F6EF` (dot `#10B981`) | Live, approved |
| warning | `#8A4B00` on `#FDF0D5` (dot `#F59E0B`) | Pending |
| error | `#B00020` on `#FBE7E9` | Rejected, errors |
| muted / tint | `#F3EADB` / `#F6E7DA` | Quiet fills, active nav background |

Radius: cards 16 px, inputs 12 px, buttons pill. Controls at least 44 px tall (48 px for inputs and main buttons). Shadow: `0 2px 8px rgba(43,30,29,0.05)`. Type: Fraunces 600 for page titles (34 px desktop / 28–30 px phone), Geist for everything else (body 15 px, inputs 16 px), Geist Mono for references. See `00-start-here/S-Components.html` for every component and state.

## Start here

| Board | Files |
| --- | --- |
| Cover | [html](00-start-here/Main.html) · [png](00-start-here/Main.png) |
| Journeys & sitemap | [html](00-start-here/S-Journeys.html) · [png](00-start-here/S-Journeys.png) |
| Components & tokens | [html](00-start-here/S-Components.html) · [png](00-start-here/S-Components.png) |

## Screens

### Sign-in, claim and access

| Screen | Route / state | Phone (360 px) | Desktop (1280 px) |
| --- | --- | --- | --- |
| Sign in | `/partner/sign-in` | [html](01-sign-in-and-claim/M-SignIn.html) · [png](01-sign-in-and-claim/M-SignIn.png) | [html](01-sign-in-and-claim/D-SignIn.html) · [png](01-sign-in-and-claim/D-SignIn.png) |
| Sign in · email link sent | `/partner/sign-in (email link sent)` | [html](01-sign-in-and-claim/M-SignInLink.html) · [png](01-sign-in-and-claim/M-SignInLink.png) | [html](01-sign-in-and-claim/D-SignInLink.html) · [png](01-sign-in-and-claim/D-SignInLink.png) |
| Reset password · request | `/partner/reset-password` | [html](01-sign-in-and-claim/M-ResetRequest.html) · [png](01-sign-in-and-claim/M-ResetRequest.png) | [html](01-sign-in-and-claim/D-ResetRequest.html) · [png](01-sign-in-and-claim/D-ResetRequest.png) |
| Reset password · check your email | `/partner/reset-password (sent)` | [html](01-sign-in-and-claim/M-ResetSent.html) · [png](01-sign-in-and-claim/M-ResetSent.png) | [html](01-sign-in-and-claim/D-ResetSent.html) · [png](01-sign-in-and-claim/D-ResetSent.png) |
| Reset password · choose a new one | `/partner/reset-password/[token]` | [html](01-sign-in-and-claim/M-ResetNew.html) · [png](01-sign-in-and-claim/M-ResetNew.png) | [html](01-sign-in-and-claim/D-ResetNew.html) · [png](01-sign-in-and-claim/D-ResetNew.png) |
| Reset password · link expired | `/partner/reset-password/[token] (expired)` | [html](01-sign-in-and-claim/M-ResetExpired.html) · [png](01-sign-in-and-claim/M-ResetExpired.png) | [html](01-sign-in-and-claim/D-ResetExpired.html) · [png](01-sign-in-and-claim/D-ResetExpired.png) |
| Claim · find your café | `/partner/claim` | [html](01-sign-in-and-claim/M-ClaimSearch.html) · [png](01-sign-in-and-claim/M-ClaimSearch.png) | [html](01-sign-in-and-claim/D-ClaimSearch.html) · [png](01-sign-in-and-claim/D-ClaimSearch.png) |
| Claim · your details | `/partner/claim?cafe=&src=` | [html](01-sign-in-and-claim/M-ClaimForm.html) · [png](01-sign-in-and-claim/M-ClaimForm.png) | [html](01-sign-in-and-claim/D-Claim.html) · [png](01-sign-in-and-claim/D-Claim.png) |
| Claim · check your email | `/partner/claim (email check)` | [html](01-sign-in-and-claim/M-ClaimSent.html) · [png](01-sign-in-and-claim/M-ClaimSent.png) | [html](01-sign-in-and-claim/D-ClaimSent.html) · [png](01-sign-in-and-claim/D-ClaimSent.png) |
| Claim · we'll call the café | `/partner/claim (we'll call)` | [html](01-sign-in-and-claim/M-ClaimCall.html) · [png](01-sign-in-and-claim/M-ClaimCall.png) | [html](01-sign-in-and-claim/D-ClaimCall.html) · [png](01-sign-in-and-claim/D-ClaimCall.png) |
| Claim · phone matches, we'll call you | `/partner/claim (phone match, we'll call you)` | [html](01-sign-in-and-claim/M-ClaimPhoneMatch.html) · [png](01-sign-in-and-claim/M-ClaimPhoneMatch.png) | [html](01-sign-in-and-claim/D-ClaimPhoneMatch.html) · [png](01-sign-in-and-claim/D-ClaimPhoneMatch.png) |
| Claim pending (signed in) | `/partner (signed in, claim pending)` | [html](01-sign-in-and-claim/M-ClaimPending.html) · [png](01-sign-in-and-claim/M-ClaimPending.png) | [html](01-sign-in-and-claim/D-ClaimPending.html) · [png](01-sign-in-and-claim/D-ClaimPending.png) |
| Signed in, no café yet | `/partner (signed in, no membership)` | [html](01-sign-in-and-claim/M-NoAccess.html) · [png](01-sign-in-and-claim/M-NoAccess.png) | [html](01-sign-in-and-claim/D-NoAccess.html) · [png](01-sign-in-and-claim/D-NoAccess.png) |
| Accept invite · set password | `/partner/accept/[token]` | [html](01-sign-in-and-claim/M-AcceptInvite.html) · [png](01-sign-in-and-claim/M-AcceptInvite.png) | [html](01-sign-in-and-claim/D-AcceptInvite.html) · [png](01-sign-in-and-claim/D-AcceptInvite.png) |
| Sign in to accept an invitation | `/partner/sign-in?invite=… (sign in to accept)` | [html](01-sign-in-and-claim/M-SignInToAccept.html) · [png](01-sign-in-and-claim/M-SignInToAccept.png) | [html](01-sign-in-and-claim/D-SignInToAccept.html) · [png](01-sign-in-and-claim/D-SignInToAccept.png) |
| Accept invitation · signed in (manager) | `/partner/accept/[token] (signed in)` | [html](01-sign-in-and-claim/M-AcceptSignedIn.html) · [png](01-sign-in-and-claim/M-AcceptSignedIn.png) | [html](01-sign-in-and-claim/D-AcceptSignedIn.html) · [png](01-sign-in-and-claim/D-AcceptSignedIn.png) |
| Portal off · coming soon | `/partner/* (PARTNER_PORTAL_ENABLED off)` | [html](01-sign-in-and-claim/M-ComingSoon.html) · [png](01-sign-in-and-claim/M-ComingSoon.png) | [html](01-sign-in-and-claim/D-ComingSoon.html) · [png](01-sign-in-and-claim/D-ComingSoon.png) |

### Owner · Overview and cafés

| Screen | Route / state | Phone (360 px) | Desktop (1280 px) |
| --- | --- | --- | --- |
| Overview | `/partner` | [html](02-owner/M-Overview.html) · [png](02-owner/M-Overview.png) | [html](02-owner/D-Overview.html) · [png](02-owner/D-Overview.png) |
| Overview · first day | `/partner (first day)` | [html](02-owner/M-OverviewFirstDay.html) · [png](02-owner/M-OverviewFirstDay.png) | [html](02-owner/D-OverviewFirstDay.html) · [png](02-owner/D-OverviewFirstDay.png) |
| Overview · manager | `/partner (manager)` | [html](02-owner/M-ManagerOverview.html) · [png](02-owner/M-ManagerOverview.png) | [html](02-owner/D-ManagerOverview.html) · [png](02-owner/D-ManagerOverview.png) |
| Overview · new manager, just joined | `/partner (manager, just accepted invitation)` | [html](02-owner/M-ManagerJoined.html) · [png](02-owner/M-ManagerJoined.png) | [html](02-owner/D-ManagerJoined.html) · [png](02-owner/D-ManagerJoined.png) |
| Cafés (chain) | `/partner/cafes` | [html](02-owner/M-Cafes.html) · [png](02-owner/M-Cafes.png) | [html](02-owner/D-Cafes.html) · [png](02-owner/D-Cafes.png) |
| Café page | `/partner/cafes/[id]` | [html](02-owner/M-Cafe.html) · [png](02-owner/M-Cafe.png) | [html](02-owner/D-Cafe.html) · [png](02-owner/D-Cafe.png) |
| Café page · edit pending | `/partner/cafes/[id] (edit pending)` | [html](02-owner/M-CafePending.html) · [png](02-owner/M-CafePending.png) | [html](02-owner/D-CafePending.html) · [png](02-owner/D-CafePending.png) |
| Café page · confirm withdraw | `/partner/cafes/[id] (withdraw dialog)` | [html](02-owner/M-WithdrawConfirm.html) · [png](02-owner/M-WithdrawConfirm.png) | [html](02-owner/D-WithdrawConfirm.html) · [png](02-owner/D-WithdrawConfirm.png) |
| Counter card · preview & download | `/partner/cafes/[id]/counter-card` | [html](02-owner/M-CounterCard.html) · [png](02-owner/M-CounterCard.png) | [html](02-owner/D-CounterCard.html) · [png](02-owner/D-CounterCard.png) |
| Counter card · Ikoyi, not placed yet | `/partner/cafes/[id]/counter-card (opened from Ikoyi's setup step)` | [html](02-owner/M-CounterCardIkoyi.html) · [png](02-owner/M-CounterCardIkoyi.png) | [html](02-owner/D-CounterCardIkoyi.html) · [png](02-owner/D-CounterCardIkoyi.png) |
| Counter card · no stamp card yet | `/partner/cafes/[id]/counter-card (no stamp code)` | [html](02-owner/M-CounterCardNone.html) · [png](02-owner/M-CounterCardNone.png) | [html](02-owner/D-CounterCardNone.html) · [png](02-owner/D-CounterCardNone.png) |

### Owner · Editing a café

| Screen | Route / state | Phone (360 px) | Desktop (1280 px) |
| --- | --- | --- | --- |
| Edit café · sections | `/partner/cafes/[id]/edit` | [html](02-owner/M-Edit.html) · [png](02-owner/M-Edit.png) | [html](02-owner/D-Edit.html) · [png](02-owner/D-Edit.png) |
| Edit · photos (upload states) | `/partner/cafes/[id]/edit · photos` | [html](02-owner/M-EditPhotos.html) · [png](02-owner/M-EditPhotos.png) | [html](02-owner/D-EditPhotos.html) · [png](02-owner/D-EditPhotos.png) |
| Edit · photo options (sheet) | `/partner/cafes/[id]/edit · photo options` | [html](02-owner/M-PhotoOptions.html) · [png](02-owner/M-PhotoOptions.png) | [html](02-owner/D-PhotoOptions.html) · [png](02-owner/D-PhotoOptions.png) |
| Edit · opening hours | `/partner/cafes/[id]/edit · hours` | [html](02-owner/M-EditHours.html) · [png](02-owner/M-EditHours.png) | [html](02-owner/D-EditHours.html) · [png](02-owner/D-EditHours.png) |
| Edit · about & contact | `/partner/cafes/[id]/edit · amenities & contact` | [html](02-owner/M-EditDetails.html) · [png](02-owner/M-EditDetails.png) | [html](02-owner/D-EditDetails.html) · [png](02-owner/D-EditDetails.png) |
| Edit · drink prices | `/partner/cafes/[id]/edit · prices` | [html](02-owner/M-EditPrices.html) · [png](02-owner/M-EditPrices.png) | [html](02-owner/D-EditPrices.html) · [png](02-owner/D-EditPrices.png) |
| Edit · review and send | `/partner/cafes/[id]/edit · review` | [html](02-owner/M-EditReview.html) · [png](02-owner/M-EditReview.png) | [html](02-owner/D-EditReview.html) · [png](02-owner/D-EditReview.png) |
| Edit history and status | `/partner/cafes/[id] · history` | [html](02-owner/M-History.html) · [png](02-owner/M-History.png) | [html](02-owner/D-History.html) · [png](02-owner/D-History.png) |

### Owner · Rewards, team and more

| Screen | Route / state | Phone (360 px) | Desktop (1280 px) |
| --- | --- | --- | --- |
| Rewards report | `/partner/rewards` | [html](02-owner/M-Rewards.html) · [png](02-owner/M-Rewards.png) | [html](02-owner/D-Rewards.html) · [png](02-owner/D-Rewards.png) |
| Rewards · custom dates (sheet) | `/partner/rewards (custom dates)` | [html](02-owner/M-RewardsDates.html) · [png](02-owner/M-RewardsDates.png) | [html](02-owner/D-RewardsDates.html) · [png](02-owner/D-RewardsDates.png) |
| Team | `/partner/team` | [html](02-owner/M-Team.html) · [png](02-owner/M-Team.png) | [html](02-owner/D-Team.html) · [png](02-owner/D-Team.png) |
| Team · invite someone | `/partner/team (invite)` | [html](02-owner/M-Invite.html) · [png](02-owner/M-Invite.png) | [html](02-owner/D-Invite.html) · [png](02-owner/D-Invite.png) |
| Team · confirm cancelling an invitation | `/partner/team (cancel invite)` | [html](02-owner/M-RevokeConfirm.html) · [png](02-owner/M-RevokeConfirm.png) | [html](02-owner/D-RevokeConfirm.html) · [png](02-owner/D-RevokeConfirm.png) |
| Team · member options (sheet) | `/partner/team (member options)` | [html](02-owner/M-MemberOptions.html) · [png](02-owner/M-MemberOptions.png) | [html](02-owner/D-MemberOptions.html) · [png](02-owner/D-MemberOptions.png) |
| Team · change role or cafés | `/partner/team (change role or cafés)` | [html](02-owner/M-MemberEdit.html) · [png](02-owner/M-MemberEdit.png) | [html](02-owner/D-MemberEdit.html) · [png](02-owner/D-MemberEdit.png) |
| More | `phone tab / desktop account menu` | [html](02-owner/M-More.html) · [png](02-owner/M-More.png) | [html](02-owner/D-More.html) · [png](02-owner/D-More.png) |
| More · manager | `phone tab / desktop account menu (manager)` | [html](02-owner/M-ManagerMore.html) · [png](02-owner/M-ManagerMore.png) | [html](02-owner/D-ManagerMore.html) · [png](02-owner/D-ManagerMore.png) |
| Settings | `/partner/settings` | [html](02-owner/M-Settings.html) · [png](02-owner/M-Settings.png) | [html](02-owner/D-Settings.html) · [png](02-owner/D-Settings.png) |

### States

| Screen | Route / state | Phone (360 px) | Desktop (1280 px) |
| --- | --- | --- | --- |
| State · loading (skeleton) | `any page · loading` | [html](03-states/M-StLoading.html) · [png](03-states/M-StLoading.png) | [html](03-states/D-StLoading.html) · [png](03-states/D-StLoading.png) |
| State · rewards, no stamps yet | `/partner/rewards · empty` | [html](03-states/M-StRewardsEmpty.html) · [png](03-states/M-StRewardsEmpty.png) | [html](03-states/D-StRewardsEmpty.html) · [png](03-states/D-StRewardsEmpty.png) |
| State · report failed to load | `/partner/rewards · error` | [html](03-states/M-StRewardsError.html) · [png](03-states/M-StRewardsError.png) | [html](03-states/D-StRewardsError.html) · [png](03-states/D-StRewardsError.png) |
| State · offline, uploads paused | `edit · offline uploads` | [html](03-states/M-StOffline.html) · [png](03-states/M-StOffline.png) | [html](03-states/D-StOffline.html) · [png](03-states/D-StOffline.png) |
| State · review with unfinished uploads | `edit review · photos not ready` | [html](03-states/M-StUploads.html) · [png](03-states/M-StUploads.png) | [html](03-states/D-StUploads.html) · [png](03-states/D-StUploads.png) |
| State · invitation expired | `/partner/accept/[token] · expired` | [html](03-states/M-StInviteExpired.html) · [png](03-states/M-StInviteExpired.png) | [html](03-states/D-StInviteExpired.html) · [png](03-states/D-StInviteExpired.png) |
| State · invitation already used | `/partner/accept/[token] · used` | [html](03-states/M-StInviteUsed.html) · [png](03-states/M-StInviteUsed.png) | [html](03-states/D-StInviteUsed.html) · [png](03-states/D-StInviteUsed.png) |
| State · invitation for another email | `/partner/accept/[token] · wrong email` | [html](03-states/M-StInviteWrongEmail.html) · [png](03-states/M-StInviteWrongEmail.png) | [html](03-states/D-StInviteWrongEmail.html) · [png](03-states/D-StInviteWrongEmail.png) |
| State · too many sign-in attempts | `/partner/sign-in · rate limited` | [html](03-states/M-StRateLimit.html) · [png](03-states/M-StRateLimit.png) | [html](03-states/D-StRateLimit.html) · [png](03-states/D-StRateLimit.png) |
| State · edit conflicts with a newer change | `edit review · conflict` | [html](03-states/M-StConflict.html) · [png](03-states/M-StConflict.png) | [html](03-states/D-StConflict.html) · [png](03-states/D-StConflict.png) |
| State · not available (404 / no access) | `404 / no access / flag off` | [html](03-states/M-StNotFound.html) · [png](03-states/M-StNotFound.png) | [html](03-states/D-StNotFound.html) · [png](03-states/D-StNotFound.png) |
| State · confirm removing a team member | `/partner/team · remove member` | [html](03-states/M-StRemove.html) · [png](03-states/M-StRemove.png) | [html](03-states/D-StRemove.html) · [png](03-states/D-StRemove.png) |
| State · claim search, no matches | `/partner/claim · no matches` | [html](03-states/M-StNoResults.html) · [png](03-states/M-StNoResults.png) | [html](03-states/D-StNoResults.html) · [png](03-states/D-StNoResults.png) |

### Admin (Coffee Sphut reviewers)

| Screen | Route / state | Phone (360 px) | Desktop (1280 px) |
| --- | --- | --- | --- |
| Admin · queue list | `/admin/partner-queue` | [html](04-admin/A-M-Queue.html) · [png](04-admin/A-M-Queue.png) | [html](04-admin/A-D-Queue.html) · [png](04-admin/A-D-Queue.png) |
| Admin · claim detail | `/admin/partner-queue/[id] (claim)` | [html](04-admin/A-M-Claim.html) · [png](04-admin/A-M-Claim.png) | [html](04-admin/A-D-Claim.html) · [png](04-admin/A-D-Claim.png) |
| Admin · edit detail, before/after | `/admin/partner-queue/[id] (café edit)` | [html](04-admin/A-M-Edit.html) · [png](04-admin/A-M-Edit.png) | [html](04-admin/A-D-Edit.html) · [png](04-admin/A-D-Edit.png) |
| Admin · edit with a conflict | `/admin/partner-queue/[id] (edit with conflict)` | [html](04-admin/A-M-EditConflict.html) · [png](04-admin/A-M-EditConflict.png) | [html](04-admin/A-D-EditConflict.html) · [png](04-admin/A-D-EditConflict.png) |
| Admin · reject with a reason (sheet) | `/admin/partner-queue/[id] (reject)` | [html](04-admin/A-M-Reject.html) · [png](04-admin/A-M-Reject.png) | [html](04-admin/A-D-Reject.html) · [png](04-admin/A-D-Reject.png) |
| Admin · decision confirmed | `/admin/partner-queue/[id] (decided)` | [html](04-admin/A-M-Done.html) · [png](04-admin/A-M-Done.png) | [html](04-admin/A-D-Done.html) · [png](04-admin/A-D-Done.png) |
| Admin · someone else decided first | `/admin/partner-queue/[id] (already decided)` | [html](04-admin/A-M-Taken.html) · [png](04-admin/A-M-Taken.png) | [html](04-admin/A-D-Taken.html) · [png](04-admin/A-D-Taken.png) |
| Admin · partners list | `/admin/partners` | [html](04-admin/A-M-Partners.html) · [png](04-admin/A-M-Partners.png) | [html](04-admin/A-D-Partners.html) · [png](04-admin/A-D-Partners.png) |
| Admin · partner detail + feature switches | `/admin/partners/[id]` | [html](04-admin/A-M-Partner.html) · [png](04-admin/A-M-Partner.png) | [html](04-admin/A-D-Partner.html) · [png](04-admin/A-D-Partner.png) |
| Admin · confirm a feature switch (sheet) | `/admin/partners/[id] (feature switch)` | [html](04-admin/A-M-FeatureConfirm.html) · [png](04-admin/A-M-FeatureConfirm.png) | [html](04-admin/A-D-FeatureConfirm.html) · [png](04-admin/A-D-FeatureConfirm.png) |

## Emails

Sender, subject and preview text are shown above each email. Build spec: `05-emails/E-Spec.html`.

| Email | Files |
| --- | --- |
| confirm your claim | [html](05-emails/E-ClaimVerify.html) · [png](05-emails/E-ClaimVerify.png) |
| claim approved + owner invitation | [html](05-emails/E-ClaimApproved.html) · [png](05-emails/E-ClaimApproved.png) |
| claim not approved | [html](05-emails/E-ClaimRejected.html) · [png](05-emails/E-ClaimRejected.png) |
| invited to a team | [html](05-emails/E-TeamInvite.html) · [png](05-emails/E-TeamInvite.png) |
| edit approved | [html](05-emails/E-EditApproved.html) · [png](05-emails/E-EditApproved.png) |
| edit not approved | [html](05-emails/E-EditRejected.html) · [png](05-emails/E-EditRejected.png) |
| sign-in link | [html](05-emails/E-SignInLink.html) · [png](05-emails/E-SignInLink.png) |
| reset password | [html](05-emails/E-PasswordReset.html) · [png](05-emails/E-PasswordReset.png) |
| Emails · build spec | [html](05-emails/E-Spec.html) · [png](05-emails/E-Spec.png) |

## Counter card (print)

Print sizes are exact at 96 px per inch. Build spec: `06-counter-card/P-Spec.html`.

| File | Files |
| --- | --- |
| A6 counter card · 105 × 148 mm | [html](06-counter-card/P-A6-Card.html) · [png](06-counter-card/P-A6-Card.png) |
| Table tent · A5 folded (148 × 105 mm faces) | [html](06-counter-card/P-Tent.html) · [png](06-counter-card/P-Tent.png) |
| A4 print sheet · 2 cards with cut marks | [html](06-counter-card/P-A4-Sheet.html) · [png](06-counter-card/P-A4-Sheet.png) |
| Counter card · build spec | [html](06-counter-card/P-Spec.html) · [png](06-counter-card/P-Spec.png) |

## Handoff notes

- **Overview** (`M-Overview`): Each café has its own 4 steps. Steps 1 (details checked) and 3 (counter card placed) are confirmed by the owner with “Looks right” and “I've placed it”. Steps 2 (reward_code set) and 4 (first redemption at this café, ever) come from data. The PRD's activation metric (a redemption in the last 30 days) is tracked separately and isn't shown here.
- **Overview · first day** (`M-OverviewFirstDay`): “Check details” opens that café's own page with “Looks right” to confirm step 1. The prototype links all three to the Lekki Phase 1 sample page. Each café has its own 4 steps. Steps 1 (details checked) and 3 (counter card placed) are confirmed by the owner with “Looks right” and “I've placed it”. Steps 2 (reward_code set) and 4 (first redemption at this café, ever) come from data. The PRD's activation metric (a redemption in the last 30 days) is tracked separately and isn't shown here.
- **Edit · opening hours** (`M-EditHours`): One shared format with the mobile app: each day stores open and close as 24-hour local times (Africa/Lagos); a close earlier than the open means the next day. Display uses 12-hour times.
- **Edit · drink prices** (`M-EditPrices`): Drink list matches the app's drink types. Whole naira only; shown in the app as “₦5,000”.
- **Rewards report** (`M-Rewards`): Sample list skips ahead to show an older row. “Café unknown (before Nov 2026)” rows (use the month the fix ships; see PRD section 6) come from redemptions recorded before redeemed_store existed. They count in chain totals, the weekly chart and the CSV for “All cafés”, and never appear when a single café is filtered.
- **More** (`M-More`): Managers see Edit history, Settings, Help and Sign out here — no Team.
- **Counter card · Ikoyi, not placed yet** (`M-CounterCardIkoyi`): Opened from Ikoyi's setup step, so Ikoyi is selected and the placement tick, print preview and café code all belong to Ikoyi. The café chosen by the launching action stays selected.
- **Overview · desktop** (`D-Overview`): Each café has its own 4 steps. Steps 1 (details checked) and 3 (counter card placed) are confirmed by the owner with “Looks right” and “I've placed it”. Steps 2 (reward_code set) and 4 (first redemption at this café, ever) come from data. The PRD's activation metric (a redemption in the last 30 days) is tracked separately and isn't shown here.
- **Counter card · Ikoyi, not placed yet · desktop** (`D-CounterCardIkoyi`): Opened from Ikoyi's setup step, so Ikoyi is selected and the placement tick, print preview and café code all belong to Ikoyi. The café chosen by the launching action stays selected.
- **Admin · queue list (desktop)** (`A-D-Queue`): Age colours always carry text: green under 12 h, amber 12–24 h, red over 24 h with “overdue”. The sidebar badge counts everything waiting.
- **Admin · decision confirmed** (`A-M-Done`): Same pattern for claim approved (owner invitation sent), claim rejected and edit rejected: what happened, which email went out, then the next item.
- **State · report failed to load** (`M-StRewardsError`): Errors never render as zero. Totals, chart and list are all replaced by this message; filters stay usable.
- **State · not available (404 / no access)** (`M-StNotFound`): Used for a café a manager isn't assigned to, and for Inventory / Recipes when the partner's feature flag is off. Same message in both cases so it never confirms the page exists.
- **State · claim search, no matches** (`M-StNoResults`): Different from a service failure, which says “We couldn't search right now” with a Try again button, never “no matches”.
- **Reset password · check your email** (`M-ResetSent`): Same message whether or not the email has an account, so the page never confirms who is registered.
- **Overview · manager** (`M-ManagerOverview`): Each café has its own 4 steps. Steps 1 (details checked) and 3 (counter card placed) are confirmed by the owner with “Looks right” and “I've placed it”. Steps 2 (reward_code set) and 4 (first redemption at this café, ever) come from data. The PRD's activation metric (a redemption in the last 30 days) is tracked separately and isn't shown here. Managers see only their cafés: no café picker when there's one, no Team, no chain totals.
- **Overview · new manager, just joined** (`M-ManagerJoined`): Lands here straight after accepting: the invitation's person and café carry through. Kemi is a manager of Ikoyi only, so there's no café picker, no Team and no chain totals.
- **Overview · first day · desktop** (`D-OverviewFirstDay`): “Check details” opens that café's own page with “Looks right” to confirm step 1. The prototype links all three to the Lekki Phase 1 sample page. Each café has its own 4 steps. Steps 1 (details checked) and 3 (counter card placed) are confirmed by the owner with “Looks right” and “I've placed it”. Steps 2 (reward_code set) and 4 (first redemption at this café, ever) come from data. The PRD's activation metric (a redemption in the last 30 days) is tracked separately and isn't shown here.
- **Overview · manager · desktop** (`D-ManagerOverview`): Each café has its own 4 steps. Steps 1 (details checked) and 3 (counter card placed) are confirmed by the owner with “Looks right” and “I've placed it”. Steps 2 (reward_code set) and 4 (first redemption at this café, ever) come from data. The PRD's activation metric (a redemption in the last 30 days) is tracked separately and isn't shown here. Managers see only their cafés: no café picker when there's one, no Team in the menu, no chain totals.
- **Overview · new manager, just joined · desktop** (`D-ManagerJoined`): Lands here straight after accepting: the invitation's person and café carry through. Kemi is a manager of Ikoyi only, so there's no café picker, no Team and no chain totals.
- **Edit · opening hours · desktop** (`D-EditHours`): Shared format with the mobile app: 24-hour local times per day (Africa/Lagos); a close earlier than the open means the next day. Shown as 12-hour times.
- **Account menu (desktop “More”)** (`D-More`): Each café has its own 4 steps. Steps 1 (details checked) and 3 (counter card placed) are confirmed by the owner with “Looks right” and “I've placed it”. Steps 2 (reward_code set) and 4 (first redemption at this café, ever) come from data. The PRD's activation metric (a redemption in the last 30 days) is tracked separately and isn't shown here.
- **Account menu · manager · desktop** (`D-ManagerMore`): Each café has its own 4 steps. Steps 1 (details checked) and 3 (counter card placed) are confirmed by the owner with “Looks right” and “I've placed it”. Steps 2 (reward_code set) and 4 (first redemption at this café, ever) come from data. The PRD's activation metric (a redemption in the last 30 days) is tracked separately and isn't shown here.
- **State · report failed to load · desktop** (`D-StRewardsError`): Errors never render as zero. Totals, chart and list are all replaced by this message; filters stay usable.
- **State · not available · desktop** (`D-StNotFound`): Used for a café a manager isn't assigned to, and for Inventory / Recipes when the partner's feature flag is off. Same message either way, so it never confirms the page exists.
- **State · claim search, no matches · desktop** (`D-StNoResults`): Different from a service failure, which says “We couldn't search right now” with a Try again button, never “no matches”.
