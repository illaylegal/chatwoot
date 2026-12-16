import telegramAccountAPI from '../telegramAccount';
import ApiClient from '../ApiClient';

describe('#TelegramAccountAPI', () => {
  it('creates correct instance', () => {
    expect(telegramAccountAPI).toBeInstanceOf(ApiClient);
    expect(telegramAccountAPI).toHaveProperty('start');
    expect(telegramAccountAPI).toHaveProperty('submitCode');
    expect(telegramAccountAPI).toHaveProperty('submitPassword');
    expect(telegramAccountAPI).toHaveProperty('setGroup');
    expect(telegramAccountAPI).toHaveProperty('disconnect');
  });

  describe('API calls', () => {
    const originalAxios = window.axios;
    const axiosMock = {
      post: vi.fn(() => Promise.resolve()),
      get: vi.fn(() => Promise.resolve()),
      patch: vi.fn(() => Promise.resolve()),
      delete: vi.fn(() => Promise.resolve()),
    };

    beforeEach(() => {
      window.axios = axiosMock;
    });

    afterEach(() => {
      window.axios = originalAxios;
    });

    it('#show reads the own account, or an inbox account', () => {
      telegramAccountAPI.show();
      expect(axiosMock.get).toHaveBeenCalledWith('/api/v1/telegram_account', {
        params: { inbox_id: undefined },
      });
      telegramAccountAPI.show({ inboxId: 4 });
      expect(axiosMock.get).toHaveBeenCalledWith('/api/v1/telegram_account', {
        params: { inbox_id: 4 },
      });
    });

    it('#start, #submitCode and #submitPassword sign in step by step', () => {
      telegramAccountAPI.start('+34600000001');
      expect(axiosMock.post).toHaveBeenCalledWith('/api/v1/telegram_account', {
        phone: '+34600000001',
      });
      telegramAccountAPI.submitCode('12345');
      expect(axiosMock.post).toHaveBeenCalledWith(
        '/api/v1/telegram_account/code',
        { code: '12345' }
      );
      telegramAccountAPI.submitPassword('secret');
      expect(axiosMock.post).toHaveBeenCalledWith(
        '/api/v1/telegram_account/password',
        { password: 'secret' }
      );
    });

    it('#setGroup and #disconnect', () => {
      telegramAccountAPI.setGroup({ chatId: -55, enabled: true, inboxId: 4 });
      expect(axiosMock.patch).toHaveBeenCalledWith(
        '/api/v1/telegram_account/groups/-55',
        { enabled: true, inbox_id: 4 }
      );
      telegramAccountAPI.disconnect();
      expect(axiosMock.delete).toHaveBeenCalledWith(
        '/api/v1/telegram_account',
        {
          params: { inbox_id: undefined },
        }
      );
    });
  });
});
