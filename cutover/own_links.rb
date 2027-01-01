# Lists the links and pictures that have the site's own full address, such as
# https://www.nzffa.org.nz/adverts/, in pages, snippets and layouts.
# Without it, as /adverts/, they'd still work if the site moved. It only reads:
# nothing is changed. Tried on a copy of Specialty Timbers NZ's pages,
# 1 January 2027.
#
#   bin/rails runner cutover/own_links.rb
class OwnLinks
  HOSTS = (%w[nzffa.org.nz] + %w[site.host dev.host].filter_map { Radiant.config[_1].presence })
          .map { _1.downcase.delete_prefix("www.") }.uniq
  # In an attribute or a stylesheet's url(), not in the words people read.
  LINK = %r{(?:=\s*["']?|url\(\s*["']?)(https?://(?:www\.)?(?:#{Regexp.union(HOSTS)})(?![\w.:-])(?:<r:[^>]*>|[^\s"'<>)])*)}i

  def run
    puts "Full addresses of #{HOSTS.join(', ')}"
    newsletters, pages = parts.partition { |part, _| part.page.title.match?(/newsletter/i) }
    show("Pages: these can be shortened", pages) { page_name(_1) }
    show("Newsletters: keep the address in any that are still emailed from the page", newsletters) { page_name(_1) }
    show("Snippets", with_links(Snippet.all)) { "snippet #{_1.name}" } if defined?(Snippet)
    show("Layouts", with_links(Layout.all)) { "layout #{_1.name}" }
  end

  private

  def parts = with_links(PagePart.includes(:page).where("content LIKE '%://%'").order(:page_id)).select { |part, _| part.page }

  def with_links(records)
    records.filter_map { |record| [record, record.content.to_s.scan(LINK).flatten] }.reject { |_, links| links.empty? }
  end

  def page_name(part)
    "/admin/pages/#{part.page_id}/edit  #{part.page.title} (#{part.name}#{", #{part.page.status.name.downcase}" unless part.page.published?})"
  end

  def show(heading, found)
    puts "\n#{heading}: #{found.sum { |_, links| links.size }}"
    found.each do |record, links|
      puts "- #{yield record}"
      links.tally.each { |link, times| puts "    #{link}#{" (#{times} times)" if times > 1}" }
    end
  end
end

OwnLinks.new.run
