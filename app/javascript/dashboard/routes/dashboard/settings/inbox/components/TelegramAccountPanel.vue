<script setup>
// ARKOS fork: an operator's own Telegram account through L'Eina's Telegram bridge.
// Without inboxId it is the signed-in user's own account: sign in (phone, code,
// two-step password), groups, disconnect. With inboxId an administrator reads the
// account behind that inbox, switches its groups or disconnects it; signing in is
// always done by the owner.
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { parseAPIErrorResponse } from 'dashboard/store/utils/api';
import telegramAccountAPI from 'dashboard/api/telegramAccount';
import Input from 'dashboard/components-next/input/Input.vue';
import NextButton from 'dashboard/components-next/button/Button.vue';
import Switch from 'dashboard/components-next/switch/Switch.vue';

const props = defineProps({
  inboxId: {
    type: Number,
    default: null,
  },
});

const emit = defineEmits(['connected']);

const SIGNING_IN_STATES = ['code_sent', 'password_needed'];

const { t } = useI18n();

const account = ref(null);
const phone = ref('');
const secret = ref('');
const isBusy = ref(false);
const isLoaded = ref(false);

const state = computed(() => account.value?.state);
const isSigningIn = computed(() => SIGNING_IN_STATES.includes(state.value));
const isConnected = computed(() => state.value === 'connected');
const isOwnAccount = computed(() => !props.inboxId);
const canStart = computed(
  () => isOwnAccount.value && (!account.value || state.value === 'revoked')
);
const secretLabel = computed(() =>
  state.value === 'code_sent'
    ? t('INBOX_MGMT.TELEGRAM_ACCOUNT.CODE.LABEL')
    : t('INBOX_MGMT.TELEGRAM_ACCOUNT.PASSWORD.LABEL')
);

const load = async () => {
  try {
    const { data } = await telegramAccountAPI.show({ inboxId: props.inboxId });
    account.value = data.telegram_account;
  } catch (error) {
    useAlert(parseAPIErrorResponse(error));
  } finally {
    isLoaded.value = true;
  }
};

const runStep = async request => {
  isBusy.value = true;
  try {
    const { data } = await request();
    account.value = data.telegram_account;
    secret.value = '';
    if (account.value?.state === 'connected') {
      emit('connected', account.value);
    }
  } catch (error) {
    const message = parseAPIErrorResponse(error);
    useAlert(
      typeof message === 'string'
        ? message
        : t('INBOX_MGMT.TELEGRAM_ACCOUNT.ERROR_MESSAGE')
    );
    await load();
  } finally {
    isBusy.value = false;
  }
};

const sendCode = () => runStep(() => telegramAccountAPI.start(phone.value));

const submitSecret = () => {
  if (state.value === 'code_sent') {
    return runStep(() => telegramAccountAPI.submitCode(secret.value));
  }
  return runStep(() => telegramAccountAPI.submitPassword(secret.value));
};

const disconnect = () =>
  runStep(() => telegramAccountAPI.disconnect({ inboxId: props.inboxId }));

const setGroup = (group, enabled) =>
  runStep(() =>
    telegramAccountAPI.setGroup({
      chatId: group.chat_id,
      enabled,
      inboxId: props.inboxId,
    })
  );

onMounted(load);
</script>

<template>
  <div class="flex flex-col gap-4">
    <p v-if="!isLoaded" class="text-body-para text-n-slate-11">
      {{ $t('INBOX_MGMT.TELEGRAM_ACCOUNT.LOADING') }}
    </p>
    <p
      v-if="state === 'revoked'"
      class="text-body-para text-n-slate-11 bg-n-alpha-1 rounded-lg p-3"
    >
      {{ $t('INBOX_MGMT.TELEGRAM_ACCOUNT.DISCONNECTED') }}
    </p>

    <form
      v-if="canStart"
      class="flex flex-wrap items-end gap-2"
      @submit.prevent="sendCode"
    >
      <Input
        v-model="phone"
        type="tel"
        class="min-w-0 flex-1"
        :label="$t('INBOX_MGMT.TELEGRAM_ACCOUNT.PHONE.LABEL')"
        :placeholder="$t('INBOX_MGMT.TELEGRAM_ACCOUNT.PHONE.PLACEHOLDER')"
      />
      <NextButton
        type="submit"
        :label="$t('INBOX_MGMT.TELEGRAM_ACCOUNT.SEND_CODE')"
        :is-loading="isBusy"
        :disabled="!phone.trim()"
      />
    </form>

    <form
      v-if="isSigningIn && isOwnAccount"
      class="flex flex-wrap items-end gap-2"
      @submit.prevent="submitSecret"
    >
      <Input
        v-model="secret"
        :type="state === 'code_sent' ? 'text' : 'password'"
        class="min-w-0 flex-1"
        :label="secretLabel"
      />
      <NextButton
        type="submit"
        :label="$t('INBOX_MGMT.TELEGRAM_ACCOUNT.CONTINUE')"
        :is-loading="isBusy"
        :disabled="!secret"
      />
      <NextButton
        type="button"
        faded
        slate
        :label="$t('INBOX_MGMT.TELEGRAM_ACCOUNT.CANCEL')"
        :disabled="isBusy"
        @click="disconnect"
      />
    </form>

    <template v-if="isConnected">
      <p class="text-body-para text-n-slate-12">
        {{
          $t('INBOX_MGMT.TELEGRAM_ACCOUNT.CONNECTED_AS', {
            phone: account.phone,
          })
        }}
      </p>
      <div class="flex flex-col gap-2">
        <h4 class="text-heading-3 text-n-slate-12">
          {{ $t('INBOX_MGMT.TELEGRAM_ACCOUNT.GROUPS_TITLE') }}
        </h4>
        <p class="text-body-para text-n-slate-11">
          {{ $t('INBOX_MGMT.TELEGRAM_ACCOUNT.GROUPS_HELP') }}
        </p>
        <p
          v-if="!account.groups?.length"
          class="text-body-para text-n-slate-11"
        >
          {{ $t('INBOX_MGMT.TELEGRAM_ACCOUNT.NO_GROUPS') }}
        </p>
        <label
          v-for="group in account.groups"
          :key="group.chat_id"
          class="flex items-center gap-2"
        >
          <Switch
            :model-value="group.enabled"
            :disabled="isBusy"
            @update:model-value="enabled => setGroup(group, enabled)"
          />
          <span class="text-body-para text-n-slate-12">{{ group.title }}</span>
        </label>
      </div>
      <div>
        <NextButton
          type="button"
          ruby
          faded
          :label="$t('INBOX_MGMT.TELEGRAM_ACCOUNT.DISCONNECT')"
          :is-loading="isBusy"
          @click="disconnect"
        />
      </div>
    </template>
  </div>
</template>
