import type { Router } from 'vue-router';

export function createRouterMock() {
  return {
    currentRoute: { value: { name: 'groceries-index', params: {} } },
    push: vi.fn(),
    replace: vi.fn(),
  } as unknown as Router;
}
