require 'rails_helper'

RSpec.describe 'Telegram account API', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :agent, email: 'ana@firm.example') }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:bridge) { 'http://telegrambridge:8830' }
  let(:bridge_env) { { 'TELEGRAM_BRIDGE_URL' => bridge, 'TELEGRAM_BRIDGE_API_KEY' => 'bridge-key' } }
  let(:base) { "/api/v1/accounts/#{account.id}/telegram_account" }
  let(:connected) do
    {
      state: 'connected', phone: '+34600000001', inbox_id: 9, owner_ref: agent.id.to_s,
      operator_ref: 'op-1', firm_ref: 'firm-a', groups: [{ chat_id: -55, title: 'Family', enabled: false }]
    }
  end

  def bridge_answers(method, path, body, status: 200)
    stub_request(method, "#{bridge}#{path}")
      .with(headers: { 'X-API-Key' => 'bridge-key' })
      .to_return(status: status, body: body.to_json, headers: { 'Content-Type' => 'application/json' })
  end

  it 'answers 503 when the bridge is not configured' do
    get base, headers: agent.create_new_auth_token, as: :json

    expect(response).to have_http_status(:service_unavailable)
  end

  it 'signs in the user\'s own account, passing their id and email to the bridge' do
    with_modified_env bridge_env do
      started = bridge_answers(:post, '/accounts', { state: 'code_sent', phone: '+34600000001' }, status: 201)
      code = bridge_answers(:post, "/accounts/#{agent.id}/code", { state: 'password_needed', phone: '+34600000001' })
      password = bridge_answers(:post, "/accounts/#{agent.id}/password", connected)

      post base, params: { phone: '+34 600 000 001' }, headers: agent.create_new_auth_token, as: :json
      expect(response.parsed_body['telegram_account']['state']).to eq('code_sent')
      post "#{base}/code", params: { code: '12345' }, headers: agent.create_new_auth_token, as: :json
      expect(response.parsed_body['telegram_account']['state']).to eq('password_needed')
      post "#{base}/password", params: { password: 'secret' }, headers: agent.create_new_auth_token, as: :json

      expect(started.with(body: { owner_ref: agent.id.to_s, owner_email: 'ana@firm.example', phone: '+34600000001' }.to_json))
        .to have_been_requested
      expect(code.with(body: { code: '12345' }.to_json)).to have_been_requested
      expect(password).to have_been_requested
      expect(response.parsed_body['telegram_account']).to eq(
        'state' => 'connected', 'phone' => '+34600000001', 'inbox_id' => 9, 'owner_id' => agent.id,
        'groups' => [{ 'chat_id' => -55, 'title' => 'Family', 'enabled' => false }]
      )
    end
  end

  it 'refuses a phone number not in international form without asking the bridge' do
    with_modified_env bridge_env do
      post base, params: { phone: '600000001' }, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
    end
  end

  it 'passes the bridge\'s refusal on, such as a user with no L\'Eina operator' do
    with_modified_env bridge_env do
      bridge_answers(:post, '/accounts', { error: 'No active staff member', code: 'telegram_sign_in_failed' }, status: 409)

      post base, params: { phone: '+34600000001' }, headers: agent.create_new_auth_token, as: :json

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.parsed_body['error']).to eq('No active staff member')
    end
  end

  it 'shows nothing for a user who never connected an account' do
    with_modified_env bridge_env do
      bridge_answers(:get, "/accounts/#{agent.id}", { error: 'No Telegram account', code: 'not_found' }, status: 404)

      get base, headers: agent.create_new_auth_token, as: :json

      expect(response.parsed_body).to eq('telegram_account' => nil)
    end
  end

  context 'with a Telegram account inbox' do
    let(:channel) do
      create(:channel_api, account: account, additional_attributes: { telegram_bridge: { owner_user_id: agent.id } })
    end
    let(:inbox) { channel.inbox }

    it 'lets an administrator read, switch groups and disconnect the owner\'s account' do
      with_modified_env bridge_env do
        bridge_answers(:get, "/accounts/#{agent.id}", connected)
        group = bridge_answers(:put, "/accounts/#{agent.id}/groups/-55", connected)
        bridge_answers(:delete, "/accounts/#{agent.id}", connected.merge(state: 'revoked'))

        get base, params: { inbox_id: inbox.id }, headers: admin.create_new_auth_token
        expect(response.parsed_body['telegram_account']['owner_id']).to eq(agent.id)
        patch "#{base}/groups/-55", params: { inbox_id: inbox.id, enabled: true }, headers: admin.create_new_auth_token, as: :json
        expect(group.with(body: { enabled: true }.to_json)).to have_been_requested
        delete base, params: { inbox_id: inbox.id }, headers: admin.create_new_auth_token, as: :json
        expect(response.parsed_body['telegram_account']['state']).to eq('revoked')
      end
    end

    it 'keeps agents off another account by inbox, even the owner (who uses their own)' do
      with_modified_env bridge_env do
        get base, params: { inbox_id: inbox.id }, headers: agent.create_new_auth_token

        expect(response).to have_http_status(:unauthorized)
      end
    end

    it 'never signs in someone else\'s account through an inbox' do
      with_modified_env bridge_env do
        post base, params: { phone: '+34600000001', inbox_id: inbox.id }, headers: admin.create_new_auth_token, as: :json

        expect(response).to have_http_status(:unprocessable_entity)
      end
    end

    it 'refuses an inbox that is not a Telegram account' do
      with_modified_env bridge_env do
        other = create(:channel_api, account: account).inbox

        get base, params: { inbox_id: other.id }, headers: admin.create_new_auth_token

        expect(response).to have_http_status(:unprocessable_entity)
      end
    end
  end
end
