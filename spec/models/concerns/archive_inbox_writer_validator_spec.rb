require 'rails_helper'

# ARKOS fork: read-only archive inboxes (docs/arkos-fork.md)
RSpec.describe ArchiveInboxWriterValidator do
  let(:account) { create(:account) }
  let(:importer) { create(:agent_bot, account: account) }
  let(:channel) { create(:channel_api, account: account, additional_attributes: { 'archive' => { 'agent_bot_id' => importer.id } }) }
  let(:conversation) { create(:conversation, account: account, inbox: channel.inbox) }

  def new_message(type = :incoming)
    build(:message, account: account, inbox: channel.inbox, conversation: conversation, message_type: type)
  end

  after { Current.reset }

  it 'refuses a message written with no signed-in actor, as the public and widget APIs do' do
    message = new_message
    expect(message).not_to be_valid
    expect(message.errors[:base]).to include(I18n.t('errors.archive_inbox.read_only'))
  end

  it 'accepts the importer' do
    Current.user = importer
    expect(new_message).to be_valid
  end

  it "accepts Chatwoot's own activity lines" do
    expect(new_message(:activity)).to be_valid
  end

  it 'does not touch an ordinary API inbox' do
    ordinary = create(:channel_api, account: account).inbox
    message = build(:message, account: account, inbox: ordinary, conversation: create(:conversation, account: account, inbox: ordinary))
    expect(message).to be_valid
  end
end
