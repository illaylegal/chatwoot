# The Telegram bridge of L'Eina (ARKOS fork, decision 0916 of ARKOS-MGMT/onboarding).
#
# An operator's own Telegram account is signed in through the bridge, which holds
# the session and mirrors the account into an API inbox it makes for its owner.
# Chatwoot's server passes each step from the dashboard; the browser never reaches
# the bridge. Configured by TELEGRAM_BRIDGE_URL and TELEGRAM_BRIDGE_API_KEY.
class TelegramBridge::Client
  class NotConfigured < StandardError; end

  class Error < StandardError
    attr_reader :status

    def initialize(status, message)
      super(message)
      @status = status
    end
  end

  TIMEOUT_SECONDS = 30

  def self.configured?
    ENV.fetch('TELEGRAM_BRIDGE_URL', '').present? && ENV.fetch('TELEGRAM_BRIDGE_API_KEY', '').present?
  end

  def initialize
    raise NotConfigured, I18n.t('errors.telegram_account.not_configured') unless self.class.configured?

    @base_url = ENV.fetch('TELEGRAM_BRIDGE_URL').chomp('/')
    @api_key = ENV.fetch('TELEGRAM_BRIDGE_API_KEY')
  end

  def start(user, phone)
    request(:post, '/accounts', { owner_ref: user.id.to_s, owner_email: user.email, phone: phone })
  end

  def submit_code(owner_id, code)
    request(:post, "/accounts/#{owner_id}/code", { code: code })
  end

  def submit_password(owner_id, password)
    request(:post, "/accounts/#{owner_id}/password", { password: password })
  end

  # The account of a Chatwoot user, or nil when they never connected one
  def account(owner_id)
    request(:get, "/accounts/#{owner_id}")
  rescue Error => e
    raise unless e.status == 404

    nil
  end

  def set_group(owner_id, chat_id, enabled)
    request(:put, "/accounts/#{owner_id}/groups/#{chat_id}", { enabled: enabled })
  end

  # Sign out of Telegram and forget the session; forget_inbox when the inbox is being deleted
  def revoke(owner_id, forget_inbox: false)
    path = "/accounts/#{owner_id}"
    path += '?forget_inbox=1' if forget_inbox
    request(:delete, path)
  end

  private

  def request(method, path, body = nil)
    response = HTTParty.send(
      method,
      "#{@base_url}#{path}",
      headers: { 'X-API-Key' => @api_key, 'Content-Type' => 'application/json' },
      body: body&.to_json,
      timeout: TIMEOUT_SECONDS
    )
    return response.parsed_response if response.success?

    raise Error.new(response.code, error_message(response))
  end

  def error_message(response)
    parsed = response.parsed_response
    message = parsed['error'] if parsed.is_a?(Hash)
    message.presence || I18n.t('errors.telegram_account.bridge_refused', status: response.code)
  end
end
