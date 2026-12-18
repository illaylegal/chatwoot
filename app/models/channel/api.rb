# == Schema Information
#
# Table name: channel_api
#
#  id                    :bigint           not null, primary key
#  additional_attributes :jsonb
#  hmac_mandatory        :boolean          default(FALSE)
#  hmac_token            :string
#  identifier            :string
#  secret                :string
#  webhook_url           :string
#  created_at            :datetime         not null
#  updated_at            :datetime         not null
#  account_id            :integer          not null
#
# Indexes
#
#  index_channel_api_on_hmac_token  (hmac_token) UNIQUE
#  index_channel_api_on_identifier  (identifier) UNIQUE
#

class Channel::Api < ApplicationRecord
  include Channelable

  self.table_name = 'channel_api'
  EDITABLE_ATTRS = [:webhook_url, :hmac_mandatory, { additional_attributes: {} }].freeze

  has_secure_token :identifier
  has_secure_token :hmac_token
  include WebhookSecretable
  validate :ensure_valid_agent_reply_time_window
  validates :webhook_url, length: { maximum: Limits::URL_LENGTH_LIMIT }
  before_destroy :sign_out_telegram_bridge_account, if: :telegram_bridge_owner_id

  def name
    'API'
  end

  # ARKOS fork: the Chatwoot user whose own Telegram account L'Eina's Telegram bridge
  # mirrors into this inbox, when the bridge made it (docs/arkos-fork.md)
  def telegram_bridge_owner_id
    additional_attributes.dig('telegram_bridge', 'owner_user_id')
  end

  # ARKOS fork: a read-only archive of another system's chats (the Kommo archive).
  # Only this agent bot, the importer, may write to it (docs/arkos-fork.md)
  def archive_agent_bot_id
    additional_attributes.dig('archive', 'agent_bot_id')
  end

  def archive?
    archive_agent_bot_id.present?
  end

  def archive_writer?(actor)
    archive? && actor.is_a?(AgentBot) && actor.id == archive_agent_bot_id.to_i
  end

  private

  # Deleting the inbox ends the Telegram session too, and the bridge forgets the inbox.
  # A bridge that cannot be told stops the deletion: the session would stay open.
  def sign_out_telegram_bridge_account
    TelegramBridge::Client.new.revoke(telegram_bridge_owner_id, forget_inbox: true)
  rescue TelegramBridge::Client::Error => e
    raise unless e.status == 404
  end

  def ensure_valid_agent_reply_time_window
    return if additional_attributes['agent_reply_time_window'].blank?
    return if additional_attributes['agent_reply_time_window'].to_i.positive?

    errors.add(:agent_reply_time_window, 'agent_reply_time_window must be greater than 0')
  end
end
