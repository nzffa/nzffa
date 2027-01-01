# NZFFA's move to Rails 8

How NZFFA's site moves from the Rails 2.3 code on `production` to Radiant 8
and the Rails 8 gems: the reader, layouts, membership manager, Windcave,
conference and marketplace. The gems are the same for every organisation;
everything that is NZFFA's own is in this folder.

| File | What it holds |
|---|---|
| `settings.yml` | every Radiant setting, with its value, the old setting it's copied from, or a decision still to make |
| `levels.yml` | forest size levels, the admin levy, magazine tiers and subscription groups |
| `special_cases.rb` | makes the old special case codes into special cases |
| `groups.yml` | moves to the reader group tree |
| `registered.rb` | makes group 255 the Registered group, for people with an account who aren't members yet |
| `radius_tags.rb` | takes out the plain `<span>`s and `<!-- -->` that kept CKEditor 4 from changing Radius tags |
| `table_classes.rb` | counts the classes on the pages' tables, to settle the editor's table styles; it changes nothing |
| `own_links.rb` | lists links and pictures that have the site's own full address, to shorten; it changes nothing |
| `checks.sql` | read-only checks on a copy of the old database |
| `check_settings.rb` | checks `settings.yml` against the membership manager's and `radiant_xero`'s lists of settings, and lists what's still to decide: `ruby -I path/to/Radiant-membership-manager-extension/lib -I path/to/radiant-xero/lib cutover/check_settings.rb` |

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
     newsletter. Check 4 counts readers in 230 or 255 but not in 211.
     Settled 26 December 2026: they aren't added to 211, or to any
     newsletter group. Show Dean the counts, including readers who haven't
     confirmed their email address.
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

- **MySQL.** The gems were tested on MySQL 8.4 on 30 December 2026. Before
  cutover:
  - Check which version of MySQL or MariaDB the server runs
    (`SELECT VERSION();`). If it isn't MySQL 8, run Radiant's and the gems'
    tests on that version first.
  - The site's Radiant must include radiant/radiant#530. Without it, settings
    with long names or values can't be saved, so the membership manager can't
    be installed, and on MySQL 5.7 or newer `r:children` gives an error.
  - Run Radiant's own migrations before any gem's.
  - MySQL can't undo a migration that stops part way: back up the database
    before running them.
- Install libvips for readers' photos and forum pictures (`apt install libvips42`, or
  `libvips42t64` on newer Ubuntu).
- The site's Gemfile includes `radiant_windcave` (the payment provider
  extension); `settings.yml` chooses it in `membership.payment_provider`.
- The Gemfile includes `radiant_xero` too, which sends orders to Xero and
  marks them paid. Its tables are the old site's, kept.
- Two-step login for the admin, `radiant_two_step`. Copy and run its migration.
  It changes nothing until people are asked to use it (see "After cutover").
  - Keep a safe copy of the site's `secret_key_base`, and take it along if the
    site moves again. Without it, the codes from people's phones can't be
    checked.
  - The server's clock has to be right, to within half a minute (`timedatectl`).
- Choose where uploads live (`config/storage.yml`): local disk on one
  server, or a cloud service.
- Let the web server take uploads of 100 MB (nginx: `client_max_body_size
  100m;`). Radiant makes a picture over `assets.max_asset_size` smaller, but
  only if it gets past the web server, whose own limit may be lower. It takes
  pictures of up to 50 MB, and one form can send several files.
- Copy the old server's asset files, for step 9.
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
   - readers: `nzffa_membership_id` → `membership_id`, with
     `membership.own_member_numbers?` on.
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
4. Apply `settings.yml` and `levels.yml`. Then back up the database and run
   `bin/rails runner cutover/registered.rb`, which shows the counts. Show them
   to Dean, then run it again with `APPLY=1` in front. It renames group 255
   Registered, makes it private and takes current members out of it. It adds
   nobody to it, and sends no emails.
   Run `cutover/special_cases.rb` the same way. It makes the old special case
   codes (107, 101, 111, 102, 204, 110 and 900) into special cases, and ticks
   them on the readers they were typed on. It lists any other codes in use:
   Readers → Special cases shows those too, each with a button to add one.
   Check with NZFFA whether PF Olsen still pays for anyone: Dean believes it
   no longer does. If not, press "Stop using" on its special case and take it
   off any readers who have it. If it does, add its head office as a reader,
   with the email address its invoices go to, and choose it as who pays for
   everyone with the special case. Until then those members are invoiced
   themselves.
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
   There's one form or page for each job now (26 December 2026):
   registration is `/account/register`, the account page `/account`, contact
   details `/account/edit_profile`, and the email address and password
   `/account/preferences`. The old `/become-a-member`, `/membership/register`,
   `/membership/details` and `/membership/update` go to them, so links in
   pages still work.
   Look in the layouts and snippets for `r:if_path` with `details`,
   `update` or `register`, and use `account`, `edit_profile` or
   `register` instead (`r:path` gives only the last part). The
   layout needs `<r:content part="signals"/>` for messages such as "Your
   account has been updated" to show.
   Check that `reader.allow_registration?` is on and the activation message
   came across: the registration page says it isn't open without them.
8. The forum (gem `radiant_forum`):
   - Copy and run its migrations. The old tables and their rows stay, and
     old discussions keep every answer as a reply. New replies can have
     comments.
   - Copy the old server's `shared/post_attachments` folder across and run
     `rake "radiant_forum:import_files[/path/to/post_attachments]"`. Look at
     the files it lists as missing.
   - The settings keep their old names. Set `forum.layout`, and check that
     layout has `<r:forum_css />`, `<r:forum_js />` and `<r:content />`, with
     `<r:content part="signals"/>` for messages. STNZ's had that inside
     `<r:hide>`, so check.
   - `locales/en.yml` here has NZFFA's "Archives" wording for it.
   - The forum has a stylesheet of its own now. Take the old rules for
     `.post`, `.new_post`, `.forum_header` and `.newmessage` out of the
     site's stylesheet, or they'll spoil its look. Then set the site's
     colours there: the gem's README has the `--forum-*` names.
   - New: a category with groups can email its new posts to them. It's off
     until ticked on the category's edit page. Links in the emails need
     `site.host`, and the sender is `email.address`.
   - New: people can follow a topic, and are then emailed about it whatever
     its category's tick. Posting in a topic follows it. So before the site
     opens, set up a queue that keeps its jobs through a restart, such as
     Solid Queue: Rails' default forgets emails it hasn't sent.
   - New: one daily summary instead of an email for each post. To offer it,
     add `bin/rails radiant_forum:daily_summaries` to cron, once a day, then
     turn on `forum.daily_summaries?`.
   - Nothing posted before the migration is marked as new to anyone.
   - New: pictures can be pasted into posts. Add `bin/rails
     radiant_forum:tidy` to cron, once a day, to delete those never posted,
     and what moderators deleted more than 30 days ago.
   - New: moderators. Name some for each category, on its page in the admin,
     and set `forum.reports_to` for reports in categories with none. Reports
     are emailed, so need the queue above.
   - New: people can thank each other for posts, unless `forum.thanks?` is
     turned off.
   - iPhone photos: `bin/rails runner 'p RadiantForum::Photo.reads_heic?'`
     should say `true`. If not, install libheif's HEVC decoder (on Debian and
     Ubuntu, `libheif-plugin-libde265` or `libde265-0`) and restart.
   - **To decide:** photos already in the forum may say where they were
     taken. New ones don't, unless `forum.attachment.keep_location?` is on.
     To clean the old ones, after bringing in the files, run
     `rake radiant_forum:clean_photos`. It can't be undone, so keep the old
     server's folder.
   - Leave out the site's own `forums/show.html.haml`: the gem now shows a
     category's description that way itself.
9. Assets and limited files. First the pictures and files in Assets (gem
   `radiant_clipped`), after the import (step 2), as it goes by the `assets`
   table:
   - Copy the old server's asset files to a private place, not the new
     site's `public`, keeping the folders `system/assets/<number>/original`.
     The old `paperclip.path` setting says where they are: normally
     `public/system/assets`, which Capistrano links to `shared/system`. Also
     check `shared/public/assets`.
   - Copy and run the gem's migrations, then run
     `rake "radiant_clipped:import_files[/path/to/copy]"`, naming the folder
     that has `system` in it. It only reads the copy, and can be run again.
   - Look at the files it lists as missing, and open some pages with pictures.
     Files keep their addresses, so links in pages and emails still work.
   - Keep the copy until the new site has been checked and backed up.

   Then limited files (gem `radiant_downloads`, after the assets and reader
   gems). The old site's downloads become assets:
   - Count the rows of the old `downloads` table. If there are none, just
     copy and run the gem's migration.
   - Otherwise keep that table, and the `permissions` rows whose
     `permitted_type` is "Download". Copy the old server's
     `secure_downloads` folder to a private place, not `public`, and run
     `rake "radiant_downloads:import_files[/path/to/secure_downloads]"`.
     Look at the files it lists as missing. Old `/downloads/12` addresses
     and the `r:download` tags keep working.
   - The old nginx rule for `/secure_downloads/` isn't needed.
   - New: whoever uploads a file can limit it to groups. It's open to anyone
     unless they do, on a group's own pages too.
10. The marketplace (gem `radiant_marketplace`, after the reader gem):
    - Copy and run its migration. The old `adverts` table and its rows stay.
    - Copy the old server's `public/attachments/images` folder across and
      run `rake "radiant_marketplace:import_pictures[/path/to/images]"`.
      Look at the pictures it lists as missing.
    - Only members with a current subscription may advertise, as on the live
      site: `marketplace.current_subscription?` in `settings.yml`.
    - In cron, `radiant:extensions:marketplace:email_warnings` becomes
      `radiant_marketplace:email_warnings`, once a day. Its links need
      `site.host`, and the sender is `email.address`.
    - Pages with their own script for the old marketplace's select boxes or
      search no longer need it.
11. The conference (gem `radiant_conference`, after the membership manager):
    - Copy and run its migration. The old `conference_subscriptions` table,
      its rows and the groups' prices stay.
    - The conference group must stay a top group, with no parent
      (`groups.yml` leaves it out of the move).
    - Registrars stay the reader ids in the conference page's
      `registrar_access_reader_ids` field, and that page must be the
      conference group's home page. Published, it also takes secretaries on
      to the member search after they register someone.
    - `conference.root_group_id` and the receipt's details are in
      `settings.yml`. Confirm the GST number for each conference, as
      branches have run them. If there's no conference at the time, leave
      the group blank.
    - Try a registration paid online before opening the next conference.

12. Membership tags and the yearly reminder:
    - Set `membership.group_lists` before opening the pages from check 15
      that use `r:branches` or `r:branch`.
    - Branch admins are now group admins. Run `group_admin.sql`, one line at
      a time, on the new site only, then check 16 again: it should find
      nothing. Sign in as a group admin who isn't the
      secretary and open their group's page. `/branch_admin/` addresses still
      work and go to `/group_admin/`.
    - In cron, `radiant:extensions:nzffa:synchronize_xero_payments` (Sundays,
      7:02) becomes `radiant_xero:sync_payments`.
    - In cron, `radiant:extensions:nzffa:subscription_email_warnings` (14
      November) becomes `radiant_membership_manager:renewal_reminders:send`.
      Run `...:list` first to see who would get it. The old
      one was sent only if the server ran the schedule; ask the server's
      administrator.
    - `r:cache` (fragment_cacher), `r:config:setting` (settings) and the
      ReaderPage type have no Rails 8 version yet. Check 15 shows whether
      the site uses them.
13. Snippets, stylesheets and page extras. All keep their old tables and
    columns, so the content is there as soon as the gems are; copy and run
    the migrations of those that have them.
    - `radiant_snippets`: nothing else to do.
    - `radiant_sheets`: check 13 lists the stylesheets and scripts that use
      a filter. Sass and SCSS need the `sass-embedded` gem in the site's
      Gemfile, and any Compass mixins replaced, as Compass is gone. Put the
      compiled JavaScript in place of any CoffeeScript.
    - `radiant_page_parts`, then `radiant_relations`, which needs it. Look
      at the pages from check 14 that use `r:related_pages` with `order`:
      the pages are now sorted, where the old site ignored the order.
    - `radiant_scheduler`: pages keep their "Appears on" and "Expires on"
      dates.
    - The tags of the old grandchildren, date, id and find-by-id
      extensions are in Radiant itself now, so those gems go.
      `r:find id="..."` now shows published pages only.
    - `radiant_navigation_tags` (`r:nav`) and `radiant_html_tags` (`r:h1`,
      `r:ul` and the like). With both, `r:nav` is the menu, as before.
    - `radiant_direct_link`: leave `dev.host` blank until the site has a dev
      address, then set it. Unpublished pages are plain text without one, and
      link there with one. It's called Page Finder in the admin now, and has a
      box above the page list for finding a page.
    - Group admins can't add or change Radius tags on their pages
      (`radiant_page_reader_group_permissions`). Tags already in a page stay,
      and only an administrator or designer can change them. Move what a
      group's pages need into the layout, or into a part of a page above
      that the layout shows with `r:content part="..." inherit="true"`.
14. The site's own search, `radiant_search`, in place of Google's search box and
    the old `radiant-search-extension`. NZFFA's pages haven't been checked for
    either yet, as there's no copy of its database.
    - Copy and run its migration, then `bin/rails radiant_search:fill`, which
      gets every page's words ready to search. The old gem goes.
    - Check 14 lists the pages of the search type and where the search tags are,
      and check 14a where Google's box is. The old tags still work.
    - If there's no search page, make one with the button in Settings, Search.
      If there is, add `<r:search:pages />` to it for the links to more results,
      and `<r:search:sign_in />`.
    - In place of Google's script and its `gcse` element, put
      `<r:search:form below="/" />` in the layout. For a box that searched one
      section, give that section's address in `below`.
    - A results page that uses `r:if_path` to show one section hides most of its
      results, now they come ten to a page. Use `below` on the form instead.
    - STNZ's `cutover/search.rb`, in its own repository, makes these changes for
      its pages, and can be copied for NZFFA's.
    - Try a search signed out, then signed in as a member. Each should find only
      the pages that person can open.
15. Spans and comments round Radius tags. They kept CKEditor 4 from changing the
    tags, and CKEditor 5 doesn't need them. Do this before anybody edits pages
    on the new site.
    - Back up the database. Run `bin/rails runner cutover/radius_tags.rb` to see
      what it would do, then again with `APPLY=1` in front to do it. It does
      everything or nothing, and only on pages: not layouts or snippets.
    - It leaves a comment that hides more than an opening or closing tag, and
      lists it.
    - Tried on Specialty Timbers' pages, where visitors saw no difference.
      NZFFA's haven't been tried, as there's no copy of its database, so look at
      a few of the pages it changes.
16. Tags under their old names. They still work, so this can wait until the site
    has settled, but do it before a Radiant release drops them. Check 17
    lists where they are.
    NZFFA's pages haven't been checked yet: there's no copy of its database.
    - Change them with Find/Replace, under Content in the admin, after a
      backup, as it has no undo. Then run check 17 again.

      | Old name | Use instead |
      |---|---|
      | `r:url` | `r:path` |
      | `r:if_url`, `r:unless_url` | `r:if_path`, `r:unless_path` |
      | `r:navigation urls="..."`, and `r:url` in it | `paths="..."`, `r:path` |
      | `r:comment` | `r:hide` (with the forum, `r:comment` shows a comment) |
      | `r:meta`, `r:rfc1123_date` | `r:field`, `r:date format="rfc1123"` |
      | `r:assets:link`, `r:assets:image` and the like | `r:asset:link`, `r:asset:image` |
      | `r:truncate`, `r:recipient:edit_url` | `r:truncated`, `r:recipient:edit_preferences_url` |
      | `r:tbdoy` | `r:tbody` |

    - Inside `r:assets:each`, `r:url` is the file's address, not the page's.
      Change it to `r:asset:url` there: `r:path` would link to the page.
      Leave `r:assets:each` itself, which isn't an old name.
    - `r:navigation` with `urls` needs Radiant's fix for it (radiant/radiant#515).
    - `lib/tasks/pests.rake`, which imported the pest pages in 2009, uses
      `Page.find_by_url`, which fails on Rails 8. Leave it out of the new site.
17. Table classes. The page editor's table menu offers the classes listed in
    `ck_editor.table_styles`. NZFFA has used the same ones as Specialty Timbers
    (px1, px2, px4, myTable and floatbox), but may not still use them all, so
    check before setting the list.
    - Run `bin/rails runner cutover/table_classes.rb`. It lists the classes on
      the pages' tables, how many tables have each, and which stylesheets have
      rules for them. It changes nothing.
    - Settle the list and the names with NZFFA, then set it in Settings,
      General, under CKEditor. Specialty Timbers' list is in `settings.yml` to
      start from. Leave out a class that no table uses or no stylesheet has
      rules for, and add any others the check finds that are worth offering.
    - Existing tables keep their classes, listed or not. To take the widths and
      other inline formatting off a table, open its page in the editor, click in
      the table and choose "Remove widths and formatting" in that menu.

18. Links with the site's own full address, such as `https://www.nzffa.org.nz/adverts/`.
    They're better as `/adverts/`, which still works if the site moves to another
    address. They work as they are, so this can wait until the site has settled.
    - Run `bin/rails runner cutover/own_links.rb`. It lists them by page, snippet
      and layout, newsletters apart. It changes nothing.
    - If NZFFA has too many to do by hand, Find/Replace, under Content in the
      admin, can change them. Back up first, as it has no undo, and check the
      newsletters afterwards, as it changes those too.
    - Shorten those in pages: click the link in the editor, open its form and
      press Update, and the editor takes the address off. Change a picture's, or
      a link in a page that isn't in CKEditor, in its code. Files and forum
      topics keep their addresses in the move, so links to them can be shortened
      too.
    - Leave the full address in a newsletter that's still emailed from its page,
      as a short link leads nowhere in an email.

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
  `r:if_layout` and `r:unless_layout` now name the page's own layout. Haml layouts and parts aren't supported yet.
- Files attached to posts in a forum with groups need signing in. Look at
  the pages and messages from check 12, which use such files.
- Pages using `r:forum:topics:latest`, `r:forum:topics:each` or
  `r:forum:posts:each` (check 12) list public forums' topics only. If
  `forum.public?` is off, they show nothing.
- Two-step login. A week or two after the move:
  - Two administrators set it up first, under Settings, Personal, and keep their
    recovery codes. Then neither can be locked out for good.
  - In Settings, Two-step login, set "Who has to use it" to "Administrators".
    Leave browsers remembered for 30 days. Group admins can choose to use it.
  - Tell the other administrators before that. They need an authenticator app on
    their phone, and are taken through setting it up when they next log in.
    Ask each to do it that week: until then, their password alone is enough.
  - Users with no email address aren't told when it's turned on or off for them.
    Check that each administrator has one.
  - If nobody can get in, the server's administrator can run
    `bin/rails "radiant_two_step:off[login]"`, with the person's login.

## 5. Last: rewrite the admin help pages

The help pages under Admin Help describe the old site, so rewrite them once
everything above is settled. The membership manager's manual
(`docs/manual.md` in its repository) explains the rules and can be linked to
or copied from.

- **Pages to rewrite:** list every page below NZFFA's Admin Help page on its
  final copy. Specialty Timbers NZ's list, in its own CUTOVER.md, is a guide,
  as many of its help pages came from NZFFA.
- **Changed most:** group admins (was branch admins) and officer roles,
  friends, newsletters written by group admins from a page, the unsubscribe
  link, conference setup, levies and fees in Settings, the Xero page, renewal
  reminders, CKEditor 5, and tags (Available Tags in the page editor).
- **Pictures** show the old admin screens, so they need taking again.
- **Leave out** what's gone, such as the old rake tasks' names. The search tags
  are in `radiant_search`'s manual.
- Links to a help page break if its address changes: keep the address, or
  redirect it.
