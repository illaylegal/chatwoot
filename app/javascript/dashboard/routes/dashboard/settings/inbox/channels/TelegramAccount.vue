<script setup>
// ARKOS fork: Add inbox › Telegram account. The signed-in administrator connects
// their own Telegram account; L'Eina's Telegram bridge makes the inbox, with them as
// its only member, once the account is connected.
import { useStore } from 'vuex';
import { useRouter } from 'vue-router';
import PageHeader from '../../SettingsSubPageHeader.vue';
import TelegramAccountPanel from '../components/TelegramAccountPanel.vue';

const store = useStore();
const router = useRouter();

const openInbox = async account => {
  await store.dispatch('inboxes/get');
  router.replace({
    name: 'settings_inbox_show',
    params: { inboxId: account.inbox_id },
  });
};
</script>

<template>
  <div class="h-full w-full p-6 col-span-6">
    <PageHeader
      :header-title="$t('INBOX_MGMT.TELEGRAM_ACCOUNT.TITLE')"
      :header-content="$t('INBOX_MGMT.TELEGRAM_ACCOUNT.DESC')"
    />
    <TelegramAccountPanel @connected="openInbox" />
  </div>
</template>
