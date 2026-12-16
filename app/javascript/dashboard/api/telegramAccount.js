/* global axios */
import ApiClient from './ApiClient';

// ARKOS fork: an operator's own Telegram account through L'Eina's Telegram bridge.
// Signing in is always the signed-in user's own account; with inboxId, an
// administrator reads or manages the account behind a Telegram account inbox.
class TelegramAccountAPI extends ApiClient {
  constructor() {
    super('telegram_account', { accountScoped: true });
  }

  show({ inboxId } = {}) {
    return axios.get(this.url, { params: { inbox_id: inboxId } });
  }

  start(phone) {
    return axios.post(this.url, { phone });
  }

  submitCode(code) {
    return axios.post(`${this.url}/code`, { code });
  }

  submitPassword(password) {
    return axios.post(`${this.url}/password`, { password });
  }

  setGroup({ chatId, enabled, inboxId }) {
    return axios.patch(`${this.url}/groups/${chatId}`, {
      enabled,
      inbox_id: inboxId,
    });
  }

  disconnect({ inboxId } = {}) {
    return axios.delete(this.url, { params: { inbox_id: inboxId } });
  }
}

export default new TelegramAccountAPI();
