# Counts the classes on the tables in pages, to settle the editor's table
# styles (ck_editor.table_styles in settings.yml). It only reads: nothing is
# changed. Tried on a copy of Specialty Timbers NZ's pages, 1 January 2027.
#
#   bin/rails runner cutover/table_classes.rb
class TableClasses
  OFFERED = %w[px1 px2 px4 myTable floatbox].freeze
  RADIUS = /<r:[^>]*>/
  # A table's tag, whose attributes may hold Radius tags.
  TABLE = /<table\b(?:#{RADIUS}|"(?:#{RADIUS}|[^"])*"|'(?:#{RADIUS}|[^'])*'|[^>"'])*>/i
  CLASSES = /\sclass\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s"'>]+))/i

  def self.of(tag) = tag.match(CLASSES)&.captures&.compact&.first.to_s.split

  def run
    used = Hash.new { |all, classes| all[classes] = [] }
    stylesheets, pages = PagePart.includes(:page).where.not(content: [nil, ""]).partition { _1.page.is_a?(StylesheetPage) }
    pages.each { |part| part.content.scan(TABLE) { |tag| used[self.class.of(tag)] << part.page_id } }

    puts "#{used.values.sum(&:size)} tables on #{used.values.flatten.uniq.size} pages"
    used.sort_by { |_, ids| -ids.size }.each do |classes, ids|
      puts "- #{classes.any? ? classes.join(' ') : '(no class)'}: #{ids.size} tables, such as on pages #{ids.uniq.first(5).join(', ')}"
    end

    puts "\nWhere each class has rules:"
    (OFFERED | used.keys.flatten).each do |name|
      sheets = stylesheets.select { _1.content.match?(/\.#{Regexp.escape(name)}(?![\w-])/) }.map { _1.page.slug }.uniq
      about = [("in the list to start from" if OFFERED.include?(name)), ("on no table" unless used.keys.flatten.include?(name))].compact
      puts "- #{name}: #{sheets.any? ? sheets.join(', ') : 'no stylesheet page'}#{" (#{about.join(', ')})" if about.any?}"
    end
  end
end

TableClasses.new.run
