import { createPinia } from 'pinia';
import { markRaw } from 'vue';
import { RouterView } from 'vue-router';
import Toast from 'vue-toastification';

import router from '@/groceries/router';
import { renderApp } from '@/lib/customizedVue';

const app = renderApp(RouterView);

const pinia = createPinia();
pinia.use(({ store }) => {
  store.router = markRaw(router);
});
app.use(pinia);

app.use(router);
app.use(Toast);
