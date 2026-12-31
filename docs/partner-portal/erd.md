# Partner portal v1: data model

Implements [PRD v1](PRD-v1.md). Migrations: `supabase/migrations/20261230*`. Access tests: `supabase/tests/partner-portal.sql`.

Reviewed against the PRD and the [designs](designs/README.md) on 30 December 2026. On Dev since that day; not in production yet.

## Diagram

Keys, statuses and links only. Every column is in the [column list](#column-list).

```mermaid
erDiagram
  Chains ||--o{ Cafe : "has"
  Chains ||--o| partners : "is run as"
  partners ||--o{ partner_members : "team"
  users ||--o{ partner_members : "signs in as"
  partners ||--o{ partner_invitations : "invites"
  partner_members ||--o{ partner_member_cafes : "manager's cafés"
  Cafe ||--o{ partner_member_cafes : "assigned to"
  Cafe ||--o| partner_cafe_setup : "onboarding"
  Cafe ||--o{ cafe_claims : "claimed through"
  cafe_claims ||--o{ cafe_claim_notes : "call notes"
  Cafe ||--o{ cafe_change_requests : "edited through"
  partners ||--o{ cafe_change_requests : "sends"
  Cafe ||--o{ cafe_drink_prices : "charges"
  drink_types ||--o{ cafe_drink_prices : "priced as"
  Cafe |o--o{ Rewards : "redeemed at"
  partners |o..o{ AdminAuditLog : "history"

  users {
    uuid id PK "auth.users"
  }
  Chains {
    uuid id PK
    boolean is_placeholder "new column"
  }
  Cafe {
    bigint id PK
    uuid chain_id FK
  }
  partners {
    uuid id PK
    uuid chain_id FK, UK
    jsonb features
    boolean founding_partner
  }
  partner_members {
    uuid id PK
    uuid partner_id FK
    uuid user_id FK
    text role "owner, manager"
  }
  partner_member_cafes {
    uuid member_id PK, FK
    bigint cafe_id PK, FK
  }
  partner_invitations {
    uuid id PK
    uuid partner_id FK
    text email
    text role "owner, manager"
    text token_hash UK
    timestamptz expires_at "7 days"
  }
  partner_cafe_setup {
    bigint cafe_id PK, FK
    timestamptz details_checked_at
    timestamptz counter_card_placed_at
  }
  cafe_claims {
    uuid id PK
    bigint cafe_id FK
    text contact_match "email, phone, none"
    text status "pending, verified, approved, rejected, withdrawn"
  }
  cafe_claim_notes {
    uuid id PK "staff only"
    uuid claim_id FK
    text body
  }
  cafe_change_requests {
    uuid id PK
    bigint cafe_id FK
    uuid partner_id FK
    text status "draft, pending, approved, rejected, withdrawn"
    jsonb changes
    jsonb base_values
  }
  drink_types {
    text id PK
    text name UK
  }
  cafe_drink_prices {
    uuid id PK
    bigint cafe_id FK
    text drink_type_id FK
    integer price_ngn
    text source "partner, user"
    timestamptz observed_at
    timestamptz superseded_at
  }
  Rewards {
    uuid id PK
    bigint redeemed_store FK "new column"
    timestamptz redeemed_at "now NULL until redeemed"
  }
  AdminAuditLog {
    bigint id PK
    uuid partner_id "new column, no foreign key"
  }
```

## Column list

`?` after a type means it can be empty. Every table has `created_at`; tables whose rows change also have `updated_at`. People are `uuid` links to `auth.users`; deleting an account empties the link, except in `partner_members`, where it removes the row.

### `partners`: one per real chain

| Column | Type | Rules |
| --- | --- | --- |
| `id` | uuid | Primary key |
| `chain_id` | uuid | → `Chains`, unique. Never a placeholder chain |
| `display_name` | text | Not blank |
| `features` | jsonb | `{}` by default. Only `inventory` and `recipes`. Changed with `set_partner_feature` |
| `founding_partner` | boolean | `false` by default |

### `partner_members`: who is in the team

| Column | Type | Rules |
| --- | --- | --- |
| `id` | uuid | Primary key |
| `partner_id` | uuid | → `partners` |
| `user_id` | uuid | → `auth.users`. Unique with `partner_id` |
| `role` | text | `owner`, `manager`. The last owner can't be removed or downgraded |
| `email_review_decisions` | boolean | `true` by default. Changed with `set_partner_emails` |
| `email_team_updates` | boolean | `true` by default. Changed with `set_partner_emails` |

### `partner_member_cafes`: cafés a manager can open

Owners get every café without rows here.

| Column | Type | Rules |
| --- | --- | --- |
| `member_id` | uuid | → `partner_members`. Primary key with `cafe_id` |
| `cafe_id` | bigint | → `Cafe`. Must belong to the partner's chain |

### `partner_invitations`

| Column | Type | Rules |
| --- | --- | --- |
| `id` | uuid | Primary key |
| `partner_id` | uuid | → `partners` |
| `email` | text | Lowercase. One open invitation per partner and email |
| `role` | text | `owner`, `manager` |
| `cafe_ids` | bigint[] | Empty for owners, at least one for managers |
| `token_hash` | text | sha256, unique. Clients can write it but never read it |
| `expires_at` | timestamptz | 7 days from now by default |
| `accepted_at` | timestamptz? | |
| `accepted_by` | uuid? | Person |
| `invited_by` | uuid? | Person |

### `partner_cafe_setup`: the two onboarding steps ticked by hand

The other two (stamp code set, first redemption) come from data.

| Column | Type | Rules |
| --- | --- | --- |
| `cafe_id` | bigint | Primary key, → `Cafe` |
| `details_checked_at` | timestamptz? | |
| `details_checked_by` | uuid? | Person. Filled in by the database |
| `counter_card_placed_at` | timestamptz? | |
| `counter_card_placed_by` | uuid? | Person. Filled in by the database |

### `cafe_claims`

| Column | Type | Rules |
| --- | --- | --- |
| `id` | uuid | Primary key |
| `cafe_id` | bigint | → `Cafe`. One open claim per café (`pending` or `verified`) |
| `claimant_name` | text | Up to 120 characters |
| `claimant_email` | text | Lowercase |
| `claimant_phone` | text | 7 to 25 characters |
| `claimant_role` | text | `owner`, `manager` |
| `note` | text? | Up to 1,000 characters |
| `source` | text | `app`, `web`, `whatsapp` |
| `contact_match` | text | `email`, `phone`, `none` |
| `status` | text | `pending`, `verified` (email confirmed), `approved`, `rejected`, `withdrawn` (by the claimant) |
| `email_confirmed_at` | timestamptz? | |
| `ip_hash` | text | For the limit of 5 an hour. Never readable by clients |
| `reviewer_id` | uuid? | Person |
| `reason` | text? | Required when rejected |
| `decided_at` | timestamptz? | |

### `cafe_claim_notes`: calls to the café, staff only

Not in the audit log, because notes can hold phone numbers and must be deletable. The log records only that a note was added or deleted.

| Column | Type | Rules |
| --- | --- | --- |
| `id` | uuid | Primary key |
| `claim_id` | uuid | → `cafe_claims`, deleted with it |
| `author_id` | uuid? | Person. Only the author or an admin can delete a note |
| `body` | text | 1 to 1,000 characters |

### `cafe_change_requests`

| Column | Type | Rules |
| --- | --- | --- |
| `id` | uuid | Primary key |
| `cafe_id` | bigint | → `Cafe`. One `pending` edit per café |
| `partner_id` | uuid | → `partners`. Filled in by the database |
| `submitted_by` | uuid? | Person. One draft each per café |
| `status` | text | `draft`, `pending`, `approved`, `rejected`, `withdrawn` |
| `changes` | jsonb | Field → new value. Fields are listed under [Edits](#how-it-works) |
| `base_values` | jsonb | Field → live value when editing began. Filled in by the database |
| `resolutions` | jsonb | How the reviewer settled each conflict |
| `note` | text? | Up to 1,000 characters |
| `reviewer_id` | uuid? | Person |
| `reason` | text? | Required when rejected |
| `withdrawn_by` | uuid? | Person. An owner can withdraw a manager's edit |
| `submitted_at` | timestamptz? | |
| `decided_at` | timestamptz? | Also set on withdrawal, so leave withdrawn edits out of the median decision time |

### `drink_types`

| Column | Type | Rules |
| --- | --- | --- |
| `id` | text | Primary key, e.g. `iced_latte` |
| `name` | text | Unique |
| `sort_order` | integer | |
| `is_active` | boolean | |

### `cafe_drink_prices`: price history

A new price adds a row and closes the old one, so nothing is overwritten. Current price: `source = 'partner'` and `superseded_at` is empty.

| Column | Type | Rules |
| --- | --- | --- |
| `id` | uuid | Primary key |
| `cafe_id` | bigint | → `Cafe` |
| `drink_type_id` | text | → `drink_types` |
| `price_ngn` | integer | Whole naira, 1 to 1,000,000 |
| `source` | text | `partner`, `user` (app check-ins, later) |
| `observed_at` | timestamptz | When the partner sent the price |
| `superseded_at` | timestamptz? | |

### Changes to existing tables

| Table | Change |
| --- | --- |
| `Chains` | Add `is_placeholder` boolean, `false` by default |
| `Rewards` | Add `redeemed_store` bigint?, → `Cafe`. `redeemed_at` loses its default, can be empty, and is emptied for rewards not redeemed |
| `RewardTransaction` | Add an index on `store_id, created_at` |
| `AdminAuditLog` | Add `partner_id` uuid?. No foreign key, so history survives a deleted partner. Editors can read rows that have one; the rest stays admin-only |
| `redeem_reward()` | Records the café that redeemed |

## Review against the v1 scope

Everything in 4.1 has the data it needs.

| Scope item | Data behind it |
| --- | --- |
| V1-01 Sign-in and invitations | Supabase Auth, `partner_invitations` |
| V1-02 Claim this café | `cafe_claims`, `cafe_claim_notes`, `my_cafe_claims` |
| V1-03 Profile editing | `cafe_change_requests`, `cafe_drink_prices`, `partner-staging` bucket |
| V1-04 Review queue | `cafe_claims`, `cafe_change_requests`, `AdminAuditLog` |
| V1-05 Reward report | `RewardTransaction`, `Rewards.redeemed_store`. The event list and CSV still need functions |
| V1-06 Overview | `SavedCafe`, `partner_cafe_setup`, `partner_first_redemptions` |
| V1-07 Team | `partner_members`, `partner_member_cafes`, `partner_invitations`, `partner_people` |
| V1-08 Counter card | `Cafe.reward_code`, `partner_cafe_setup`. The install source is open question 2 |
| V1-09 Feature flags | `partners.features`, `AdminAuditLog` |
| 4.2 Inventory and recipes | None in v1, on purpose. The flags are there |
| 4.3 Out of v1 | No billing, plan, sales or order tables, on purpose |

Kept in the browser, not the database: dismissing an overview notice. The admin "Common reasons" buttons only fill in `reason`.

## Decisions

| Question | Choice | Why |
| --- | --- | --- |
| `partners` table or columns on `Chains`? | Separate table | `Chains` is publicly readable, so features and founding status would be too |
| New audit table? | Reuse `AdminAuditLog`, plus `partner_id` | PRD section 3 asks for it, and the admin activity page already reads it |
| New staff helper? | Reuse `is_staff()` | It already checks `AdminUser` |
| `create` / `remove` edit types | Left out | PRD O-3 dropped them for v1. A `type` column can be added later |
| Parked cafés | `Chains.is_placeholder` | See below |
| Who reads a partner's change log? | Admins and editors | Editors review claims and edits too. Decided 30 December 2026 |
| Founding partner end date | None for now | Decided 30 December 2026. If that changes, add `founding_until date` |

**Placeholder chains.** `Cafe.chain_id` can't be empty, so 116 of the 128 cafés sit in a chain called `TEMP` (30 December 2026). Owners see every café in their chain, so a partner on `TEMP` would open all 116 to one person. The database refuses a partner on a placeholder chain. The backfill gives each parked café its own chain, keeps Nosta Coffee's three cafés together and Junior Cafe's two (they are listed at the top of the script), and approving a claim does the same for any café parked later.

### Open questions

1. **Partners list.** The backfill creates a partner for every chain (about 122), but the design lists partners only once a claim is approved, with a "since" date. Suggested: list only partners with a member, invitation or claim, and use the first owner's join date. No schema change.
2. **Install source.** `/get?cafe=<id>` should record which café's card led to an install. Suggested: a PostHog event, not a table.
3. **Café limit of 5** (PRD decision 6, pending). It lives only in the PRD. Suggested: no column until plans return.
4. **App check-ins.** A `user` price doesn't record who sent it. The mobile work that adds check-ins has to decide that; v1 only writes `partner` prices.

## How it works

**Claims.** `submit_cafe_claim` and `confirm_cafe_claim_email` can only be run with the server's service-role key, after the captcha. If the public key could run them, the captcha and the limit of 5 per IP per hour could be skipped. Approval needs a confirmed email or `p_confirmed_by_call`, and `p_speaks_for_chain` when the chain has more than one café. Once signed in, `my_cafe_claims` and `withdraw_cafe_claim` work on claims sent with the person's confirmed email address.

**Edits.** A partner writes a draft row directly; a trigger records the live value of each field when editing starts. `submit_`, `withdraw_`, `approve_` and `reject_cafe_change` are the only way to change a status. If a live value has changed since, both sending and approving stop with `live_value_changed` and list the fields in `error.details`. The caller answers with the live value the person was shown, so a further change stops it again.

| Field in `changes` | Stored in | Rule |
| --- | --- | --- |
| `time_open` | `Cafe.time_open` | `{"Monday": {"open": "08:00", "close": "18:00"}}`. Missing day = closed; close before open = next day |
| `amenities` | `Cafe.amenities` | The app's five ids |
| `description` | `Cafe.description` | Up to 500 characters |
| `phone_number`, `email`, `link` | `Cafe` | |
| `instagram` | `Cafe.social_media.Instagram` | Full URL, as the app expects. The form should turn `@name` into one |
| `photos` | `Cafe.image_url` (first), then `CafeImages` | Up to 8; live URLs or `<cafe_id>/<uuid>.jpg` in `partner-staging` |
| `drink_prices` | `cafe_drink_prices` | `{"latte": 3500}`, 3 to 5 drinks, whole naira |

**Approving photos.** SQL can't move Storage files, so the server copies each staged photo to `media/cafes/` first, then passes the final URLs as `p_photos`.

**Reports.** `partner_reward_summary` and `partner_cafe_saves` return counts only, in Lagos time. Redemptions with no recorded café appear only in an owner's whole-chain total. `partner_first_redemptions` gives the date of each café's first one.

**Names.** `partner_people` turns the ids partners can see into names: the team, and whoever sent or withdrew an edit, ticked a setup step or sent an invitation. Owners and staff also get current members' emails. Managers get only their own. Partners see a reviewer as "Coffee Sphut".

**Features.** Staff change `partners.features` only through `set_partner_feature(partner, feature, on, reason)`. The reason goes in the change log. A new feature name has to be added to that function and to the check on `partners.features`.

## Left for Phase 3

- Reading an invitation before signing in (partner name, cafés) for the accept screen
- The paged reward event list and CSV, with anonymised customer references
