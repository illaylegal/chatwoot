# An operator's own Telegram account, connected through L'Eina's Telegram bridge
# (ARKOS fork; docs/arkos-fork.md).
#
# Signing in (create, code, password) is always the signed-in user's own account:
# nobody connects someone else's Telegram. Reading, switching groups and
# disconnecting act on the user's own account, or, with inbox_id, on the account
# behind a Telegram account inbox, which only administrators may do.
class Api::V1::Accounts::TelegramAccountsController < Api::V1::Accounts::BaseController
  PHONE_FORMAT = /\A\+[1-9]\d{6,14}\z/

  before_action :fetch_inbox, only: [:show, :update_group, :destroy]
  before_action :ensure_own_account, only: [:create, :code, :password]

  rescue_from TelegramBridge::Client::NotConfigured, with: :render_not_configured
  rescue_from TelegramBridge::Client::Error, with: :render_bridge_error
  rescue_from SocketError, Errno::ECONNREFUSED, Net::OpenTimeout, Net::ReadTimeout, with: :render_unreachable

  def show
    render_account(bridge.account(owner_id))
  end

  def create
    phone = params.require(:phone).to_s.delete(' ')
    return render_unprocessable(I18n.t('errors.telegram_account.invalid_phone')) unless PHONE_FORMAT.match?(phone)

    render_account(bridge.start(Current.user, phone))
  end

  def code
    render_account(bridge.submit_code(owner_id, params.require(:code).to_s.strip))
  end

  def password
    render_account(bridge.submit_password(owner_id, params.require(:password).to_s))
  end

  def update_group
    enabled = ActiveModel::Type::Boolean.new.cast(params.require(:enabled))
    render_account(bridge.set_group(owner_id, Integer(params[:chat_id]), enabled))
  end

  def destroy
    render_account(bridge.revoke(owner_id))
  end

  private

  def bridge
    @bridge ||= TelegramBridge::Client.new
  end

  def fetch_inbox
    return if params[:inbox_id].blank?

    @inbox = Current.account.inboxes.find(params[:inbox_id])
    authorize @inbox, :update?
    render_unprocessable(I18n.t('errors.telegram_account.not_a_telegram_inbox')) if inbox_owner_id.blank?
  end

  def ensure_own_account
    render_unprocessable(I18n.t('errors.telegram_account.not_a_telegram_inbox')) if params[:inbox_id].present?
  end

  def owner_id
    @inbox ? inbox_owner_id : Current.user.id
  end

  def inbox_owner_id
    return unless @inbox.channel.is_a?(Channel::Api)

    @inbox.channel.telegram_bridge_owner_id
  end

  # What the dashboard needs, never the bridge's references or anything of the session
  def render_account(account)
    return render(json: { telegram_account: nil }) if account.nil?

    render json: {
      telegram_account: account.slice('state', 'phone', 'inbox_id', 'groups').merge('owner_id' => owner_id)
    }
  end

  def render_unprocessable(message)
    render json: { error: message }, status: :unprocessable_entity
  end

  def render_not_configured(error)
    render json: { error: error.message }, status: :service_unavailable
  end

  def render_bridge_error(error)
    status = error.status == 404 ? :not_found : :unprocessable_entity
    status = :service_unavailable if error.status >= 500
    render json: { error: error.message }, status: status
  end

  def render_unreachable
    render json: { error: I18n.t('errors.telegram_account.bridge_unreachable') }, status: :service_unavailable
  end
end
