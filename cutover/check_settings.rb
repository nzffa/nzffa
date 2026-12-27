# Checks settings.yml against the membership manager's and radiant-xero's
# own lists of settings: every setting is there, none is misspelt, each has exactly one of value,
# from, decide or default, and the values already known pass the gem's own
# checks. Lists what's still to decide.
#
#   ruby -I path/to/Radiant-membership-manager-extension/lib -I path/to/radiant-xero/lib cutover/check_settings.rb
#
# Exits 1 if anything is wrong; open decisions alone don't fail it.
require "yaml"
require "radiant_membership_manager"
require "radiant_xero/settings"

KINDS = %w[value from decide default].freeze
file = File.expand_path("settings.yml", __dir__)
entries = YAML.safe_load_file(file)
gem_keys = RadiantMembershipManager::Organisation::SETTINGS.map(&:key) + RadiantXero::Settings::KEYS
problems = []

(gem_keys - entries.keys).each { |key| problems << "#{key}: missing" }
entries.each do |key, entry|
  if key.start_with?("membership.") && !gem_keys.include?(key)
    problems << "#{key}: not a membership manager or Xero setting"
    next
  end
  kinds = KINDS & entry.to_h.keys
  problems << "#{key}: needs exactly one of #{KINDS.join(', ')} (has #{kinds.empty? ? 'none' : kinds.join(', ')})" unless kinds.size == 1
  extra = entry.to_h.keys - KINDS - %w[note]
  problems << "#{key}: unknown #{extra.join(', ')}" if extra.any?
end

known = entries.select { |key, entry| gem_keys.include?(key) && entry.to_h.key?("value") }
                .transform_values { |entry| entry["value"].to_s }
pending = entries.select { |key, entry| entry.to_h.key?("from") || entry.to_h.key?("decide") }.keys
# Settings copied or still to decide can't be checked yet: leave their own
# errors out, and give them a stand-in value so rules that need them set
# (such as a members group for main groups) don't complain.
stand_ins = pending.select { |key| gem_keys.include?(key) }.to_h { |key| [key, nil] }
RadiantMembershipManager::Organisation.errors(stand_ins.merge(known)).each do |key, message|
  problems << "#{key}: #{message}" unless pending.include?(key)
end

RadiantXero::Settings::KEYS.each do |key|
  message = RadiantXero::Settings.problem(key, known[key])
  problems << "#{key}: #{message}" if message
end

decisions = entries.select { |_, entry| entry.to_h.key?("decide") }
copied = entries.count { |_, entry| entry.to_h.key?("from") }

puts "#{entries.size} settings: #{known.size} set, #{copied} copied from the old site, #{decisions.size} to decide."
decisions.each { |key, entry| puts "  decide #{key}: #{entry['decide']}" }
if problems.any?
  puts "\n#{problems.size} problems:"
  problems.each { |p| puts "  #{p}" }
  exit 1
end
