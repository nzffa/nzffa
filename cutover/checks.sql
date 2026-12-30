-- Read-only checks on a copy of NZFFA's old MySQL database, before cutover.
-- None of these change anything. Run them on the copy, not on the live
-- database, and keep the results with the cutover notes: several decisions
-- in CUTOVER.md wait on these numbers. They show counts and group ids, not
-- members' details.

-- 1. The old settings the cutover reads (settings.yml from:, levels.yml
--    from_setting:, groups.yml from_setting:).
SELECT `key`, `value` FROM config
WHERE `key` LIKE 'nzffa.%' OR `key` LIKE 'conference.%' OR `key` LIKE 'reader.%'
ORDER BY `key`;

-- 2. The groups named in settings.yml and groups.yml, to check each id is
--    the group we think it is.
SELECT id, name, ancestry FROM `groups`
WHERE id IN (80, 81, 82, 203, 204, 205, 209, 211, 214, 216, 219, 220, 226, 229, 230, 232, 235, 237, 240, 255)
ORDER BY id;

-- 3. Branches and action groups, with their levy and Xero account codes
--    (levy current, levy advance, admin levy current). Settles the open
--    admin levy question: do the branches list the same admin account?
SELECT g.id, g.name, g.ancestry, g.annual_levy, g.account_codes
FROM `groups` g
WHERE g.ancestry IN (
  (SELECT `value` FROM config WHERE `key` = 'nzffa.branches_group_id'),
  (SELECT `value` FROM config WHERE `key` = 'nzffa.action_groups_group_id'))
ORDER BY g.ancestry, g.name;

SELECT SUBSTRING_INDEX(account_codes, ',', -1) AS admin_account, COUNT(*) AS groups_listing_it
FROM `groups`
WHERE ancestry IN (
  (SELECT `value` FROM config WHERE `key` = 'nzffa.branches_group_id'),
  (SELECT `value` FROM config WHERE `key` = 'nzffa.action_groups_group_id'))
GROUP BY admin_account;

-- 4. Readers in 230 (FFT newsletter) or 255 (which becomes Registered) but
--    not in 211 (the one newsletter). They stay out of it (Dean, 26 December
--    2026). Then all readers, and those who haven't confirmed their email
--    address, as registered.rb shows.
SELECT COUNT(*) AS readers, SUM(activated_at IS NULL) AS unconfirmed FROM readers;
SELECT COUNT(DISTINCT m.reader_id) AS in_230_or_255_not_211
FROM memberships m
WHERE m.group_id IN (230, 255)
  AND m.reader_id NOT IN (SELECT reader_id FROM memberships WHERE group_id = 211);

-- 5. Special cases in use, by code.
SELECT special_cases, COUNT(*) AS readers
FROM readers WHERE special_cases IS NOT NULL AND special_cases <> ''
GROUP BY special_cases ORDER BY readers DESC;

-- 6. Placeholder email addresses (digits@nzffa.org.nz).
SELECT COUNT(*) AS placeholder_emails FROM readers WHERE email REGEXP '^[0-9]+@nzffa\\.org\\.nz$';

-- 7. Orders that would all be sent to Xero once: needs_xero_update was
--    never cleared by the old code.
SELECT COUNT(*) AS stuck_orders, MIN(created_at), MAX(created_at)
FROM orders WHERE needs_xero_update = 1 AND created_at >= '2020-01-01' AND amount <> 0;

-- 8. Page permissions stored under a page subclass.
SELECT permitted_type, COUNT(*) FROM permissions
WHERE permitted_type NOT IN ('Page', 'Message')
GROUP BY permitted_type;

-- 9. Pages that become members-only for the first time: below a page with
--    groups, with none of their own. List them for Dean to check with NZFFA.
--    (Needs the page tree walked; the import task does this. This finds the
--    restricted pages to start from.)
SELECT p.id, p.title, p.slug, COUNT(*) AS groups
FROM pages p JOIN permissions pm ON pm.permitted_id = p.id AND pm.permitted_type = 'Page'
GROUP BY p.id, p.title, p.slug ORDER BY p.id;

-- 10. Layouts the nested layout change affects: those named by an
--     r:inside_layout and using r:layout, r:if_layout, r:unless_layout or
--     r:body; and any Haml layouts or parts.
SELECT id, name FROM layouts
WHERE content REGEXP 'r:(layout|if_layout|unless_layout|body)'
  AND name IN (SELECT DISTINCT SUBSTRING_INDEX(SUBSTRING_INDEX(content, 'r:inside_layout name="', -1), '"', 1)
               FROM layouts WHERE content LIKE '%r:inside_layout%');
SELECT id, name, content_type FROM layouts WHERE content_type LIKE '%haml%';
SELECT COUNT(*) AS haml_parts FROM page_parts WHERE filter_id LIKE '%haml%';

-- 11. Gravatar mentions to reword (readers upload photos now).
SELECT 'message' AS kind, id, subject AS title FROM messages WHERE body LIKE '%gravatar%'
UNION ALL
SELECT 'page part', page_id, name FROM page_parts WHERE content LIKE '%gravatar%';

-- 12. The forum: how much there is, which forums have groups, and the pages
--     and messages using its files or listing its topics.
SELECT (SELECT COUNT(*) FROM forums) AS forums, (SELECT COUNT(*) FROM topics) AS topics, (SELECT COUNT(*) FROM posts) AS posts,
       (SELECT COUNT(*) FROM post_attachments) AS files, (SELECT COUNT(*) FROM topics WHERE forum_id IS NULL) AS topics_without_a_forum;
SELECT f.id, f.name, COUNT(p.id) AS `groups`
FROM forums f LEFT JOIN permissions p ON p.permitted_id = f.id AND p.permitted_type = 'Forum'
GROUP BY f.id, f.name ORDER BY f.id;
SELECT 'message' AS kind, id, subject AS title FROM messages WHERE body LIKE '%post_attachments/%'
UNION ALL
SELECT 'page part', page_id, name FROM page_parts
WHERE content LIKE '%post_attachments/%' OR content REGEXP 'forum:(topics|posts):(latest|each)';

-- 13. Stylesheets and scripts that use a filter (Sass, SCSS or Coffee).
SELECT p.class_name, p.slug, pp.filter_id, pp.content LIKE '%compass%' AS mentions_compass
FROM page_parts pp JOIN pages p ON p.id = pp.page_id
WHERE p.class_name IN ('StylesheetPage', 'JavascriptPage') AND pp.filter_id <> ''
ORDER BY p.class_name, p.slug;

-- 14. Pages of the search type, and the parts, layouts and snippets with
--     tags for search, menus, related pages and HTML elements.
SELECT id, slug, status_id FROM pages WHERE class_name = 'SearchPage';
SELECT 'page part' AS kind, page_id AS id, name FROM page_parts
WHERE content REGEXP '<r:(search|nav|related_pages|highlight|truncate_and_strip|div|span|p|a|li|ul|img|h[1-6]|section|article)[ :/>]'
UNION ALL
SELECT 'layout', id, name FROM layouts
WHERE content REGEXP '<r:(search|nav|related_pages|highlight|truncate_and_strip|div|span|p|a|li|ul|img|h[1-6]|section|article)[ :/>]'
UNION ALL
SELECT 'snippet', id, name FROM snippets
WHERE content REGEXP '<r:(search|nav|related_pages|highlight|truncate_and_strip|div|span|p|a|li|ul|img|h[1-6]|section|article)[ :/>]';

-- 14a. Google's search box.
SELECT page_id, name FROM page_parts WHERE content LIKE '%cse.google%' OR content LIKE '%gcse%';
SELECT id, name FROM layouts WHERE content LIKE '%cse.google%' OR content LIKE '%gcse%';
SELECT id, name FROM snippets WHERE content LIKE '%cse.google%' OR content LIKE '%gcse%';

-- 15. Pages of the ReaderPage type, the settings pages could show, and
--     everything with a tag for membership, officers, branches, menus by
--     descendant, fragment caching or settings.
SELECT id, slug, status_id FROM pages WHERE class_name = 'ReaderPage';
SELECT 'page part' AS kind, page_id AS id, name FROM page_parts WHERE content REGEXP '<r:(cache|config:setting|branch(es)?|action_groups?|secretary|president|councillor|newsletter_editor|treasurer|hello_or_login|hello_or_blank|register|admin_link|recipient:subscription_[a-z_]+|absolutize_relative_links|(if|unless)_descendant_or_self|child_with_corresponding_slug)[ :/>]'
UNION ALL
SELECT 'layout', id, name FROM layouts WHERE content REGEXP '<r:(cache|config:setting|branch(es)?|action_groups?|secretary|president|councillor|newsletter_editor|treasurer|hello_or_login|hello_or_blank|register|admin_link|recipient:subscription_[a-z_]+|absolutize_relative_links|(if|unless)_descendant_or_self|child_with_corresponding_slug)[ :/>]'
UNION ALL
SELECT 'snippet', id, name FROM snippets WHERE content REGEXP '<r:(cache|config:setting|branch(es)?|action_groups?|secretary|president|councillor|newsletter_editor|treasurer|hello_or_login|hello_or_blank|register|admin_link|recipient:subscription_[a-z_]+|absolutize_relative_links|(if|unless)_descendant_or_self|child_with_corresponding_slug)[ :/>]'
UNION ALL
SELECT 'message', id, subject FROM messages WHERE body REGEXP '<r:(cache|config:setting|branch(es)?|action_groups?|secretary|president|councillor|newsletter_editor|treasurer|hello_or_login|hello_or_blank|register|admin_link|recipient:subscription_[a-z_]+|absolutize_relative_links|(if|unless)_descendant_or_self|child_with_corresponding_slug)[ :/>]';

-- 16. What still says branch admin, which is now group admin (group_admin.sql).
--     The first query writes the change for each home page's field, a line
--     per page; the second lists the pages, layouts, snippets and messages
--     with the old field name, address or words. Both find nothing once
--     every line has been run.
SELECT p.id, p.title, CONCAT('UPDATE page_fields SET name = ''group_admin_access_reader_ids'' WHERE page_id = ', p.id,
       ' AND name = ''branch_admin_access_reader_ids'';') AS to_run
FROM page_fields f JOIN pages p ON p.id = f.page_id WHERE f.name = 'branch_admin_access_reader_ids' ORDER BY p.id;
SELECT 'page part' AS kind, page_id AS id, name FROM page_parts WHERE LOWER(content) LIKE '%branch\_admin%' OR LOWER(content) LIKE '%branch admin%'
UNION ALL
SELECT 'layout', id, name FROM layouts WHERE LOWER(content) LIKE '%branch\_admin%' OR LOWER(content) LIKE '%branch admin%'
UNION ALL
SELECT 'snippet', id, name FROM snippets WHERE LOWER(content) LIKE '%branch\_admin%' OR LOWER(content) LIKE '%branch admin%'
UNION ALL
SELECT 'message', id, subject FROM messages WHERE LOWER(body) LIKE '%branch\_admin%' OR LOWER(body) LIKE '%branch admin%';

-- 17. Everything with a tag under its old name (CUTOVER.md, section 3). The
--     last column marks parts with r:url inside a list of assets, where it's
--     the file's address: look at those by hand.
SELECT 'page part' AS kind, page_id AS id, name, content LIKE '%<r:assets:%' AND content LIKE '%<r:url%' AS by_hand FROM page_parts WHERE content REGEXP '<r:(url|if_url|unless_url|navigation[^>]* urls|comment|meta|rfc1123_date|tbdoy|truncate|recipient:edit_url|assets:(top_padding|width|height|caption|asset_file_name|asset_content_type|asset_file_size|id|filename|image|flash|thumbnail|url|link|extension|if_content_type|page:title|page:url|title))[ :=/>]'
UNION ALL
SELECT 'layout', id, name, content LIKE '%<r:assets:%' AND content LIKE '%<r:url%' FROM layouts WHERE content REGEXP '<r:(url|if_url|unless_url|navigation[^>]* urls|comment|meta|rfc1123_date|tbdoy|truncate|recipient:edit_url|assets:(top_padding|width|height|caption|asset_file_name|asset_content_type|asset_file_size|id|filename|image|flash|thumbnail|url|link|extension|if_content_type|page:title|page:url|title))[ :=/>]'
UNION ALL
SELECT 'snippet', id, name, content LIKE '%<r:assets:%' AND content LIKE '%<r:url%' FROM snippets WHERE content REGEXP '<r:(url|if_url|unless_url|navigation[^>]* urls|comment|meta|rfc1123_date|tbdoy|truncate|recipient:edit_url|assets:(top_padding|width|height|caption|asset_file_name|asset_content_type|asset_file_size|id|filename|image|flash|thumbnail|url|link|extension|if_content_type|page:title|page:url|title))[ :=/>]'
UNION ALL
SELECT 'message', id, subject, body LIKE '%<r:assets:%' AND body LIKE '%<r:url%' FROM messages WHERE body REGEXP '<r:(url|if_url|unless_url|navigation[^>]* urls|comment|meta|rfc1123_date|tbdoy|truncate|recipient:edit_url|assets:(top_padding|width|height|caption|asset_file_name|asset_content_type|asset_file_size|id|filename|image|flash|thumbnail|url|link|extension|if_content_type|page:title|page:url|title))[ :=/>]';
