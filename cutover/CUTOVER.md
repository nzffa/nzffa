# NZFFA's move to Rails 8

How NZFFA's site moves from the Rails 2.3 code on `production` to Radiant 8
and the Rails 8 gems: the reader, layouts, membership manager, Windcave,
conference and marketplace. The gems are the same for every organisation;
everything that is NZFFA's own is in this folder.

| File | What it holds |
|---|---|
| `settings.yml` | every Radiant setting, with its value, the old setting it's copied from, or a decision still to make |
| `levels.yml` | forest size levels, the admin levy, magazine tiers and subscription groups |
| `groups.yml` | moves to the reader group tree |
| `checks.sql` | read-only checks on a copy of the old database |
| `check_settings.rb` | checks `settings.yml` against the membership manager's list of settings, and lists what's still to decide: `ruby -I path/to/Radiant-membership-manager-extension/lib cutover/check_settings.rb` |

Still to come, as the port gets there: the Rails 8 site app itself (once
Radiant settles how sites are made, radiant/radiant#466), and the import
task that reads the old database into the new tables (once the membership
manager's engine has them).

## 1. Before cutover

1. Take a copy of the old database and run `checks.sql` on the copy.
2. Settle every `decide:` in `settings.yml`, `levels.yml` and `groups.yml`
   with NZFFA, using the check results. They include:
   - **Admin levy accounts** (open since 15 Dec 2026): with main groups on,
     the admin levy goes to the main group's admin account, as before.
     Check 3 shows whether the branches list the same admin account; then
     decide whether to keep that or always use the add-on's own accounts.
   - **Newsletter readers**: 230 (FFT newsletter) is no longer a
     newsletter. Check 4 counts readers in 230 or 255 but not in 211;
     decide whether to add them to 211.
   - **Card surcharge**: the old site charged 2.3%. Check NZFFA's card
     fees and NZ surcharge law at the time.
   - **Page permissions under page subclasses** (check 8): the old site
     ignored them. Convert them to `Page`, which restricts those pages for
     the first time, or drop them.
   - **Pages that become members-only** (check 9): pages now inherit the
     groups of the pages above them; the old site went by each page's own
     groups. List the pages below restricted ones and check them with NZFFA.
   - **Orders stuck for Xero** (check 7): they'll all be sent once at the
     first sync. Check them first.
3. Tell NZFFA about the price change: a life member whose main group is an
   action group no longer pays its levy (the old code charged it).
4. Confirm NZFFA's business details: The Terrace address, phone, fax,
   GST number, charity statement and donation signatory.
5. Ask Windcave for REST API credentials (replacing PxPay 1.0), and confirm
   the UAT host, Basic auth and session states. Test on staging with
   `windcave.test_mode?` on (Windcave's test host, no card charged).

## 2. The server

- Install libvips for readers' photos (`apt install libvips42`, or
  `libvips42t64` on newer Ubuntu).
- The site's Gemfile includes `radiant_windcave` (the payment provider
  extension); `settings.yml` chooses it in `membership.payment_provider`.
- Choose where uploads live (`config/storage.yml`): local disk on one
  server, or a cloud service.
- Rails credentials (never in this repository):
  - `windcave:` REST API `username` and `api_key`
  - `xero:` the Xero app's client id and secret
  - `active_record_encryption:` keys for the Xero tokens
    (`bin/rails db:encryption:init`)

## 3. Cutover

1. Put the old site into maintenance and take the final database copy.
2. Run the import into the new site (task to come). It copies readers with
   `crypted_password` and `password_salt` unchanged: old passwords are
   checked and replaced with bcrypt at each reader's next sign-in, so send
   **no** password reset email. `nzffa_membership_id` becomes the member
   number; subscriptions' `belongs_to_fft` becomes subscription group 229,
   `tree_grower_delivery_location` and `nz_tree_grower_copies` the magazine
   tier and copies, `main_branch_id` the main group.
   The membership manager's migration keeps the old tables and rows and
   adds generic columns; the import then fills them and removes NZFFA's
   own columns:
   - readers: `nzffa_membership_id` → `membership_id`.
   - subscriptions: `ha_of_planted_trees` → `level` ("0 - 10" → `0-10`,
     "11 - 40" → `11-40`, "41+" → `41-plus`); `main_branch_id` → `main_group_id`;
     `receive_tree_grower_magazine`, `tree_grower_delivery_location` and
     `nz_tree_grower_copies` → `magazine_tier` (`new_zealand`,
     `australia`, `everywhere_else`) and `magazine_copies`;
     `contribute_to_research_fund`, `research_fund_contribution_amount`
     and `research_fund_contribution_is_donation` → `contribution_amount`
     and `contribution_is_donation`; `belong_to_fft` → a
     `group_subscriptions` row for group 229 where it isn't there already.
     Then remove those columns, and `membership_type`, `term` and
     `special_interest_groups`.
   - groups: each branch's and action group's `annual_levy` and
     `account_codes` → a `subscription_groups` row (levels.yml), then
     remove the two columns.
   - Drop the old `subscriptions_branches` and `action_groups_subscriptions`
     tables once `group_subscriptions` is checked against them.
3. Apply `groups.yml` on the new site only (the old site needs today's tree).
4. Apply `settings.yml` and `levels.yml`.
5. Copy `locales/en.yml` here into the new site's `config/locales/` (the
   membership pages' own wording). Carry over the site's own locale texts
   from `config/locales/en.yml`
   (reader wording and message option labels). Model labels and messages
   now go under `activerecord.attributes."radiant_reader/reader"` and the
   like, not `reader`.
6. In the site's `/css/subscription-form.css` stylesheet page, which the
   printed invoice and renewal form load, rename the classes
   `nzffa-logo-box` → `logo-box`, `nzffa-logo` → `logo`,
   `nzffa-address` → `org-address` and `nzffa-contact-details` →
   `org-contact-details`.
7. Set `reader.layout`.

## 4. After cutover

- The office signs in to Xero once from the Xero admin page: the
  connection's tokens now live encrypted in the database, not in
  `config/application.yml`.
- Map NZFFA's bank accounts for the payment sync: 1-1000 Direct Debit,
  1-1180 Cheque, anything else Credit Card.
- Members sign in again: old sessions and remember-me cookies don't carry
  over.
- Reword messages and pages that mention Gravatar (check 11).
- Check the layouts from check 10: inside a nested layout, `r:layout`,
  `r:if_layout`, `r:unless_layout` and `r:body` now name the page's own
  layout. Haml layouts and parts aren't supported yet.
- Conference receipts: start the `conference.receipt_*` settings from
  `RadiantConference::Receipt::NZFFA_SETTINGS`, and confirm the GST number
  for each conference (branches have run them; the old receipt showed
  76-367-043).
