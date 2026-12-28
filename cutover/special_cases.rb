# Makes NZFFA's old special case codes into the membership manager's special
# cases (Readers → Special cases), meaning what the old code did with them.
# Everyone with a code typed on them gets its case. Run it on the new site
# only, once settings.yml and levels.yml are done.
#
#   bin/rails runner cutover/special_cases.rb            shows the counts, changes nothing
#   APPLY=1 bin/rails runner cutover/special_cases.rb    does it
#
# Check the names and notes with NZFFA first. The notes
# are the old printed account's. It shows counts, not members' details.
EVERYTHING = { free_subscription: true, free_levies: true, free_magazine: true }.freeze
CASES = [
  { code: "107", name: "Life member", **EVERYTHING,
    note: "As you are a Life Member of NZFFA, your base subscription is paid by the association. However, you are welcome to purchase any of the Optional Additional items below:" },
  { code: "101", name: "Branch life member", description: "The branch is invoiced for the member's subscription", **EVERYTHING,
    note: "As you are a Life Member of your branch, your base subscription is paid by the branch. However, you are welcome to purchase any of the Optional Additional items below:" },
  { code: "111", name: "Paid branch life member", description: "The branch is invoiced for the branch levy, and the member pays the rest",
    free_levies: true, note: "Paid branch life member." },
  { code: "102", name: "Complimentary magazine", free_magazine: true },
  { code: "204", name: "Direct debit",
    note: "Pay for Additional Options separately from the Direct Debit or contact us to change the amount" },
  # The invoice is PF Olsen's now, so the old note telling the member that
  # it's sent to their head office isn't needed. Check it's still wanted
  # (CUTOVER.md).
  { code: "110", name: "PF Olsen", description: "PF Olsen's head office is invoiced", paid_by_another: true },
  { code: "900", name: "Options only", description: "The old code did nothing with this" }
].freeze

manager = RadiantMembershipManager
abort "Apply settings.yml first: members should choose a main group." unless manager.organisation.main_group?
abort "Apply levels.yml first: no charges are marked as free in special cases." unless manager::SpecialCase.base_charges.exists?

ActiveRecord::Base.transaction do
  CASES.each do |attributes|
    if manager::SpecialCase.exists?(code: attributes[:code]) then puts "- #{attributes[:name]} is there already"
    else puts "- #{attributes[:name]}: #{manager::SpecialCase.create!(attributes).reader_special_cases.count} readers"
    end
  end
  left = manager::OldSpecialCases.unmatched
  puts "- codes with no special case: #{left.map { |code, count| "#{code} (#{count})" }.join(', ')}" if left.any?
  unchosen = manager::SpecialCase.where(paid_by_another: true, payer_id: nil).pluck(:name)
  puts "- choose who pays, in Readers → Special cases (members are invoiced until then): #{unchosen.join(', ')}" if unchosen.any?
  apply = ENV["APPLY"] == "1"
  puts apply ? "Done." : "Nothing changed. Run it with APPLY=1 to do this."
  raise ActiveRecord::Rollback unless apply
end
