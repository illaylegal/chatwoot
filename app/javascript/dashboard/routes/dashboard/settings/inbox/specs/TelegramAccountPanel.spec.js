import { flushPromises, mount } from '@vue/test-utils';
import telegramAccountAPI from 'dashboard/api/telegramAccount';
import TelegramAccountPanel from '../components/TelegramAccountPanel.vue';

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('vue-i18n', () => ({ useI18n: () => ({ t: key => key }) }));
vi.mock('dashboard/api/telegramAccount', () => ({
  default: {
    show: vi.fn(),
    start: vi.fn(),
    submitCode: vi.fn(),
    submitPassword: vi.fn(),
    setGroup: vi.fn(),
    disconnect: vi.fn(),
  },
}));

const answer = telegramAccount =>
  Promise.resolve({ data: { telegram_account: telegramAccount } });

const connected = {
  state: 'connected',
  phone: '+34600000001',
  inbox_id: 9,
  groups: [{ chat_id: -55, title: 'Family Garcia', enabled: false }],
};

const mountPanel = props =>
  mount(TelegramAccountPanel, {
    props,
    global: {
      mocks: { $t: key => key },
      stubs: {
        Input: {
          props: ['modelValue', 'label'],
          emits: ['update:modelValue'],
          template:
            '<input :aria-label="label" :value="modelValue" @input="$emit(\'update:modelValue\', $event.target.value)" />',
        },
        NextButton: {
          props: ['label'],
          template: '<button v-bind="$attrs">{{ label }}</button>',
        },
        Switch: {
          props: ['modelValue'],
          emits: ['update:modelValue'],
          template:
            '<input type="checkbox" :checked="modelValue" @change="$emit(\'update:modelValue\', $event.target.checked)" />',
        },
      },
    },
  });

describe('TelegramAccountPanel', () => {
  beforeEach(() => {
    vi.clearAllMocks();
  });

  it('signs in the own account with the phone, then the code', async () => {
    telegramAccountAPI.show.mockReturnValue(answer(null));
    telegramAccountAPI.start.mockReturnValue(
      answer({ state: 'code_sent', phone: '+34600000001' })
    );
    telegramAccountAPI.submitCode.mockReturnValue(answer(connected));
    const wrapper = mountPanel({});
    await flushPromises();

    await wrapper
      .find('input[aria-label="INBOX_MGMT.TELEGRAM_ACCOUNT.PHONE.LABEL"]')
      .setValue('+34600000001');
    await wrapper.find('form').trigger('submit');
    await flushPromises();
    expect(telegramAccountAPI.start).toHaveBeenCalledWith('+34600000001');

    await wrapper
      .find('input[aria-label="INBOX_MGMT.TELEGRAM_ACCOUNT.CODE.LABEL"]')
      .setValue('12345');
    await wrapper.find('form').trigger('submit');
    await flushPromises();

    expect(telegramAccountAPI.submitCode).toHaveBeenCalledWith('12345');
    expect(wrapper.emitted('connected')[0][0]).toEqual(connected);
    expect(wrapper.text()).toContain('Family Garcia');
  });

  it('lets an administrator manage the account of an inbox, never sign it in', async () => {
    telegramAccountAPI.show.mockReturnValue(answer(connected));
    telegramAccountAPI.setGroup.mockReturnValue(answer(connected));
    telegramAccountAPI.disconnect.mockReturnValue(
      answer({ ...connected, state: 'revoked' })
    );
    const wrapper = mountPanel({ inboxId: 4 });
    await flushPromises();

    expect(telegramAccountAPI.show).toHaveBeenCalledWith({ inboxId: 4 });
    await wrapper.find('input[type="checkbox"]').setValue(true);
    await flushPromises();
    expect(telegramAccountAPI.setGroup).toHaveBeenCalledWith({
      chatId: -55,
      enabled: true,
      inboxId: 4,
    });

    await wrapper.find('button[type="button"]').trigger('click');
    await flushPromises();
    expect(telegramAccountAPI.disconnect).toHaveBeenCalledWith({ inboxId: 4 });
    expect(wrapper.text()).toContain(
      'INBOX_MGMT.TELEGRAM_ACCOUNT.DISCONNECTED'
    );
    expect(wrapper.find('form').exists()).toBe(false);
  });
});
