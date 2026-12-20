import { createRouter, createWebHistory } from 'vue-router';

import Groceries from '@/groceries/Groceries.vue';
import { routeForStore, useGroceriesStore } from '@/groceries/store';

const routes = [
  { path: '/groceries', name: 'groceries-index', component: Groceries },
  {
    path: '/groceries/spouse/:slug',
    name: 'groceries-spouse-store',
    component: Groceries,
  },
  {
    path: '/groceries/:slug',
    name: 'groceries-store',
    component: Groceries,
  },
];

const router = createRouter({
  history: createWebHistory(),
  routes,
});

router.beforeEach((to) => {
  if (to.name !== 'groceries-index') return;

  const currentStore = useGroceriesStore().currentStore;
  if (currentStore) return { ...routeForStore(currentStore), replace: true };
});

export default router;
