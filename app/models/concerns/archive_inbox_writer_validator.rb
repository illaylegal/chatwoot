# ARKOS fork: an archive inbox (Channel::Api#archive?) is read-only. Every new message
# except Chatwoot's own activity lines is refused unless the archive's importer, the
# agent bot it names, writes it. Each write path (agent, bot, public and widget API)
# reaches this check (docs/arkos-fork.md).
class ArchiveInboxWriterValidator < ActiveModel::Validator
  def validate(record)
    return if record.activity?

    channel = record.inbox&.channel
    return unless channel.is_a?(Channel::Api) && channel.archive?
    return if channel.archive_writer?(Current.user)

    record.errors.add(:base, I18n.t('errors.archive_inbox.read_only'))
  end
end
