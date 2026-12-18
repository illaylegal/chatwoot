require 'rails_helper'

# ARKOS fork: read-only archive inboxes (docs/arkos-fork.md)
RSpec.describe 'Archive inbox messages', type: :request do
  let(:account) { create(:account) }
  let(:importer) { create(:agent_bot, account: account) }
  let(:channel) { create(:channel_api, account: account, additional_attributes: { 'archive' => { 'agent_bot_id' => importer.id } }) }
  let(:inbox) { channel.inbox }
  let(:contact) { create(:contact, account: account) }
  let(:contact_inbox) { create(:contact_inbox, contact: contact, inbox: inbox) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact, contact_inbox: contact_inbox, status: :resolved) }
  let(:messages_url) { api_v1_account_conversation_messages_url(account_id: account.id, conversation_id: conversation.display_id) }
  let(:archived_at) { Time.zone.parse('2025-03-04 10:15:00').to_i }

  def post_as(token, params)
    post messages_url, params: params, headers: { api_access_token: token }, as: :json
  end

  context 'when the importer writes' do
    it 'keeps the original time and the archived author of an outgoing message' do
      post_as(importer.access_token.token, { content: 'Le esperamos el lunes', created_at: archived_at, sender_name: 'Ana López' })

      expect(response).to have_http_status(:success)
      message = conversation.messages.last
      expect(message.created_at.to_i).to eq(archived_at)
      expect(message.sender).to be_nil
      expect(message.additional_attributes['sender_name']).to eq('Ana López')
      expect(conversation.reload.last_activity_at.to_i).to eq(archived_at)
    end

    it 'adds an incoming message from the contact without reopening the conversation' do
      post_as(importer.access_token.token, { content: 'Hola', message_type: 'incoming', created_at: archived_at })

      expect(response).to have_http_status(:success)
      message = conversation.messages.last
      expect(message.sender).to eq(contact)
      expect(message.created_at.to_i).to eq(archived_at)
      expect(conversation.reload.status).to eq('resolved')
    end

    it 'refuses a time that is not a past Unix time' do
      post_as(importer.access_token.token, { content: 'x', created_at: 'yesterday' })
      expect(response).to have_http_status(:unprocessable_entity)

      post_as(importer.access_token.token, { content: 'x', created_at: 1.day.from_now.to_i })
      expect(response).to have_http_status(:unprocessable_entity)
      expect(conversation.messages.count).to eq(0)
    end
  end

  context 'when anyone else writes' do
    it 'refuses an agent reply and an agent note' do
      admin = create(:user, account: account, role: :administrator)

      post_as(admin.access_token.token, { content: 'reply' })
      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to include(I18n.t('errors.archive_inbox.read_only'))

      post_as(admin.access_token.token, { content: 'note', private: true })
      expect(response).to have_http_status(:unprocessable_entity)
      expect(conversation.messages.count).to eq(0)
    end

    it 'refuses another agent bot' do
      post_as(create(:agent_bot, account: account).access_token.token, { content: 'bot reply' })

      expect(response).to have_http_status(:unprocessable_entity)
      expect(conversation.messages.count).to eq(0)
    end

    it 'refuses a contact writing through the public API' do
      post "/public/api/v1/inboxes/#{channel.identifier}/contacts/#{contact_inbox.source_id}/conversations/#{conversation.display_id}/messages",
           params: { content: 'from the client API' }, as: :json

      expect(response).not_to have_http_status(:success)
      expect(conversation.messages.count).to eq(0)
    end
  end

  it 'never lets the conversation be replied to' do
    expect(conversation.can_reply?).to be(false)
  end

  it 'leaves an ordinary API inbox writable by its agents' do
    ordinary = create(:channel_api, account: account).inbox
    other = create(:conversation, account: account, inbox: ordinary)
    admin = create(:user, account: account, role: :administrator)

    post api_v1_account_conversation_messages_url(account_id: account.id, conversation_id: other.display_id),
         params: { content: 'reply', created_at: archived_at, sender_name: 'Someone' },
         headers: { api_access_token: admin.access_token.token }, as: :json

    expect(response).to have_http_status(:success)
    message = other.messages.last
    expect(message.sender).to eq(admin)
    expect(message.created_at.to_i).not_to eq(archived_at)
  end
end
