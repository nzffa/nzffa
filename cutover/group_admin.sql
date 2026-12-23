-- Branch admins are now called group admins. These change NZFFA's pages to
-- match, one at a time. Run them on the new site's database only, after the
-- import: the old site needs the old names until it's turned off.

-- 1. Each group's home page: the field that lists its group admins. Without
--    this only the group's secretary can open its pages. Check 16 in
--    checks.sql writes a line for each page; run it on the final copy of
--    the database and put its lines here:
--    UPDATE page_fields SET name = 'group_admin_access_reader_ids' WHERE page_id = ... AND name = 'branch_admin_access_reader_ids';

-- 2. The pages, layouts, snippets and messages with the old address, field
--    name or words, from the second query of check 16. Write a line for
--    each, such as these for a page with a link, and for instructions:
--    UPDATE page_parts SET content = REPLACE(content, '/branch_admin/229"', '/group_admin/229"') WHERE page_id = ... AND name = 'body';
--    UPDATE page_parts SET content = REPLACE(content, 'branch_admin_access_reader_ids', 'group_admin_access_reader_ids') WHERE page_id = ... AND name = 'body';
--    Old addresses still work, so a missed link isn't broken. A missed
--    field name in instructions is wrong.

-- 3. Then tell Specialty Timbers NZ, whose pages 1537 and 5656 link here:
--    part 7 of its group_admin.sql can be run.
