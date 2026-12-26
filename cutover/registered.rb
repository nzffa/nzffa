# Makes NZFFA's group 255 the Registered group: people with an account who
# aren't members yet. Agreed with Dean on 26 December 2026. Run it on the
# new site only, once the import, settings.yml and groups.yml are done.
#
#   bin/rails runner cutover/registered.rb            shows the counts, changes nothing
#   APPLY=1 bin/rails runner cutover/registered.rb    does it
#
# Nobody is added to it or to a newsletter group, and no emails are sent. It
# shows counts, not members' details.
class NzffaRegistered
  MEMBERS, REGISTERED, NEWSLETTER = 232, 255, 211

  def self.run(apply:)
    ActiveRecord::Base.transaction do
      new.run
      puts apply ? "Done." : "Nothing changed. Run it with APPLY=1 to do this."
      raise ActiveRecord::Rollback unless apply
    end
  end

  def run
    settings = RadiantMembershipManager.organisation
    abort "Make the settings first: the members group should be #{MEMBERS}, the Registered group #{REGISTERED} and the newsletter group #{NEWSLETTER}." unless
      [settings.members_group_id, settings.non_members_group_id, settings.newsletter_group_id] == [MEMBERS, REGISTERED, NEWSLETTER]
    group = RadiantReader::Group.find(REGISTERED)
    members = RadiantReader::Group.all.select { RadiantMembershipManager::RegisteredGroup.member_group?(_1) }.map(&:id)
    abort "No branches are below the members group. Apply groups.yml first." if members.one?

    readers = RadiantReader::Reader
    say "readers: #{readers.count}, of whom #{readers.where(activated_at: nil).count} haven't confirmed their email address"
    say "members, in group #{MEMBERS} or one below it: #{in_groups(members).size}"
    now = in_groups(REGISTERED)
    say "in \"#{group.name}\" (#{REGISTERED}) now: #{now.size}, of whom #{(now - in_groups(NEWSLETTER)).size} aren't in the newsletter group, and stay out of it"
    ended = [settings.past_members_group_id, settings.non_renewed_members_group_id, settings.resigned_group_id].compact
    say "  past, non-renewed or resigned members among them, who stay in it: #{((now & in_groups(ended)) - in_groups(members)).size}"

    # Nobody is in both.
    leaving = now & in_groups(members)
    RadiantReader::Membership.where(group_id: REGISTERED, reader_id: leaving).delete_all
    group.update!(name: "Registered", public: false)
    say "members who leave it: #{leaving.size}"
    say "#{REGISTERED} is now called Registered, with #{in_groups(REGISTERED).size} readers"
  end

  private

  def say(text) = puts("- #{text}")
  def in_groups(ids) = RadiantReader::Membership.where(group_id: ids).distinct.pluck(:reader_id)
end

NzffaRegistered.run(apply: ENV["APPLY"] == "1")
