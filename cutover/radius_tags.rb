# Takes out what was put round Radius tags to keep CKEditor 4 from changing them:
# a <span> with nothing in it but <span>, and <!-- --> round a tag that opens or
# closes. CKEditor 5 doesn't need them. Visitors see the same page.
# Tried on a copy of Specialty Timbers NZ's pages, 31 December 2026.
#
#   bin/rails runner cutover/radius_tags.rb            shows what it would do
#   APPLY=1 bin/rails runner cutover/radius_tags.rb    does it
#
# It does everything or nothing. It can be run again: it then finds nothing to do.
class RadiusTagCleanUp
  RADIUS = %r{</?r:[^>]*>}
  # A comment, a Radius tag, an HTML tag (attributes may hold Radius tags), text,
  # or a < that starts none of them.
  TOKEN = %r{<!--.*?-->|#{RADIUS}|</?[a-zA-Z][^\s/>]*(?:\s+[^\s=/>]+(?:\s*=\s*(?:"[^"]*"|'[^']*'|[^\s"'>]+))?)*\s*/?>|[^<]+|<}m
  # Only tags that open or close. A comment round anything else hides it, so it stays.
  WRAPPED = %r{<!--((?:\s*(?:<r:[^>]*[^/>]>|</r:[^>]*>))+\s*)-->}

  def self.run(apply:)
    ActiveRecord::Base.transaction do
      new.run
      puts apply ? "Done." : "Nothing changed. Run it with APPLY=1 to do this."
      raise ActiveRecord::Rollback unless apply
    end
    Rails.cache.clear if apply
  end

  def self.clean(text) = without_spans(text.gsub(WRAPPED) { $1.strip })

  # Texts whose spans don't pair up are left alone.
  def self.without_spans(text)
    tokens = text.scan(TOKEN)
    open = []
    drop = []
    tokens.each_with_index do |token, i|
      open.each { _1[:radius] = true } if token.match?(RADIUS)
      if token.match?(/\A<span[\s>]/i)
        open << { at: i, bare: token.match?(/\A<span\s*>\z/i) }
      elsif token.match?(%r{\A</span\s*>\z}i)
        span = open.pop or return text
        drop.push(span[:at], i) if span[:bare] && span[:radius]
      end
    end
    return text if open.any?

    tokens.each_with_index.filter_map { |token, i| token unless drop.include?(i) }.join
  end

  def run
    parts = spans = comments = 0
    pages = []
    PagePart.where("content LIKE '%r:%'").find_each do |part|
      clean = self.class.clean(part.content)
      next if clean == part.content

      abort "Page #{part.page_id}, #{part.name}: its Radius tags would change. Nothing was changed." unless
        clean.scan(RADIUS) == part.content.scan(RADIUS)
      parts += 1
      comments += part.content.scan(WRAPPED).size
      spans += part.content.scan(/<span\s*>/i).size - clean.scan(/<span\s*>/i).size
      pages << part.page_id
      # Not a change anybody made, so it isn't recorded as one.
      part.update_columns(content: clean)
    end
    puts "- #{parts} parts of #{pages.uniq.size} pages: #{spans} spans and #{comments} comments round Radius tags taken out"
    left = PagePart.where("content LIKE '%<!--%r:%'").select { |part| part.content.scan(/<!--.*?-->/m).any? { _1.include?("r:") } }
    left.each { puts "- left alone: a comment on page #{_1.page_id}, #{_1.name}, hides more than a tag" }
  end
end

RadiusTagCleanUp.run(apply: ENV["APPLY"] == "1") unless ENV["TEST_ONLY"]
