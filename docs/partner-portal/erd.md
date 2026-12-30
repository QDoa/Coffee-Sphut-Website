# Partner portal v1: data model

Implements [PRD v1](PRD-v1.md). Migrations: `supabase/migrations/20261230*`. Access tests: `supabase/tests/partner-portal.sql`.

```mermaid
erDiagram
  Chains ||--o{ Cafe : "has"
  Chains ||--o| partners : "is run as"
  partners ||--o{ partner_members : "team"
  partners ||--o{ partner_invitations : "invites"
  partner_members ||--o{ partner_member_cafes : "manager's cafés"
  Cafe ||--o{ partner_member_cafes : ""
  Cafe ||--o{ cafe_claims : "claimed through"
  Cafe ||--o{ cafe_change_requests : "edited through"
  partners ||--o{ cafe_change_requests : "sends"
  Cafe ||--o| partner_cafe_setup : "onboarding"
  Cafe ||--o{ cafe_drink_prices : "charges"
  drink_types ||--o{ cafe_drink_prices : ""
  Cafe ||--o{ Rewards : "redeemed_store"

  Chains { uuid id PK
    boolean is_placeholder "new" }
  partners { uuid id PK
    uuid chain_id UK
    text display_name
    jsonb features
    boolean founding_partner }
  partner_members { uuid id PK
    uuid partner_id FK
    uuid user_id FK
    text role "owner, manager" }
  partner_member_cafes { uuid member_id PK
    bigint cafe_id PK }
  partner_invitations { uuid id PK
    uuid partner_id FK
    text email
    text role
    bigint_array cafe_ids
    text token_hash "sha256, never readable"
    timestamptz expires_at "7 days"
    timestamptz accepted_at }
  cafe_claims { uuid id PK
    bigint cafe_id FK
    text claimant_email
    text claimant_phone
    text contact_match "email, phone, none"
    text status "pending, verified, approved, rejected"
    uuid reviewer_id
    text reason }
  cafe_change_requests { uuid id PK
    bigint cafe_id FK
    uuid partner_id FK
    uuid submitted_by
    text status "draft, pending, approved, rejected, withdrawn"
    jsonb changes
    jsonb base_values
    jsonb resolutions
    uuid reviewer_id
    text reason }
  partner_cafe_setup { bigint cafe_id PK
    timestamptz details_checked_at
    timestamptz counter_card_placed_at }
  drink_types { text id PK
    text name }
  cafe_drink_prices { uuid id PK
    bigint cafe_id FK
    text drink_type_id FK
    integer price_ngn
    text source "partner, user"
    timestamptz superseded_at }
  Rewards { bigint redeemed_store "new"
    timestamptz redeemed_at "now NULL until redeemed" }
```

## Decisions

| Question | Choice | Why |
| --- | --- | --- |
| `partners` table or columns on `Chains`? | Separate table | `Chains` is publicly readable, so features and founding status would be too |
| New audit table? | Reuse `AdminAuditLog`, plus `partner_id` | PRD section 3 asks for it, and the admin activity page already reads it |
| New staff helper? | Reuse `is_staff()` | It already checks `AdminUser` |
| `create` / `remove` edit types | Left out | PRD O-3 dropped them for v1. A `type` column can be added later |
| Parked cafés | `Chains.is_placeholder` | See below |

**Placeholder chains.** `Cafe.chain_id` can't be empty, so 116 of the 128 cafés sit in a chain called `TEMP` (30 December 2026). Owners see every café in their chain, so a partner on `TEMP` would open all 116 to one person. The database refuses a partner on a placeholder chain. The backfill gives each parked café its own chain (it still has to be changed to keep Nosta Coffee's three cafés together, and Junior Cafe's two), and approving a claim does the same for any café parked later.

## How it works

**Claims.** `submit_cafe_claim` and `confirm_cafe_claim_email` can only be run with the server's service-role key, after the captcha. If the public key could run them, the captcha and the limit of 5 per IP per hour could be skipped. Approval needs a confirmed email or `p_confirmed_by_call`, and `p_speaks_for_chain` when the chain has more than one café.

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

**Reports.** `partner_reward_summary` and `partner_cafe_saves` return counts only, in Lagos time. Redemptions with no recorded café appear only in an owner's whole-chain total.

## Left for Phase 3

- Reading an invitation before signing in (partner name, cafés) for the accept screen
- The paged reward event list and CSV, with anonymised customer references
- Email preferences from the Settings screen, and call notes on claims
