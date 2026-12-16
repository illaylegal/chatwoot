# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Channel::Api do
  # This validation happens in ApplicationRecord
  describe 'length validations' do
    let(:channel_api) { create(:channel_api) }

    context 'when it validates webhook_url length' do
      it 'valid when within limit' do
        channel_api.webhook_url = 'a' * Limits::URL_LENGTH_LIMIT
        expect(channel_api.valid?).to be true
      end

      it 'invalid when crossed the limit' do
        channel_api.webhook_url = 'a' * (Limits::URL_LENGTH_LIMIT + 1)
        channel_api.valid?
        expect(channel_api.errors[:webhook_url]).to include("is too long (maximum is #{Limits::URL_LENGTH_LIMIT} characters)")
      end
    end
  end

  describe 'a Telegram account inbox of the Telegram bridge' do
    let(:account) { create(:account) }
    let(:channel_api) { create(:channel_api, account: account, additional_attributes: { telegram_bridge: { owner_user_id: 41 } }) }
    let(:bridge_env) { { 'TELEGRAM_BRIDGE_URL' => 'http://telegrambridge:8830', 'TELEGRAM_BRIDGE_API_KEY' => 'bridge-key' } }

    it 'names its owner' do
      expect(channel_api.telegram_bridge_owner_id).to eq(41)
      expect(create(:channel_api, account: account).telegram_bridge_owner_id).to be_nil
    end

    it 'signs the account out and has the bridge forget the inbox when deleted' do
      with_modified_env bridge_env do
        revoke = stub_request(:delete, 'http://telegrambridge:8830/accounts/41?forget_inbox=1')
                 .to_return(status: 200, body: { state: 'revoked' }.to_json, headers: { 'Content-Type' => 'application/json' })

        channel_api.destroy!

        expect(revoke).to have_been_requested
      end
    end

    it 'is not deleted while the bridge cannot be told' do
      with_modified_env bridge_env do
        stub_request(:delete, 'http://telegrambridge:8830/accounts/41?forget_inbox=1').to_return(status: 503, body: '{}')

        expect { channel_api.destroy! }.to raise_error(TelegramBridge::Client::Error)
        expect(described_class.exists?(channel_api.id)).to be(true)
      end
    end
  end
end
