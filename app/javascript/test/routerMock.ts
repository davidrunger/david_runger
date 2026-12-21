import type { Router } from 'vue-router';

export function createRouterMock(routeName: string) {
  return {
    currentRoute: { value: { name: routeName, params: {} } },
    push: vi.fn(),
    replace: vi.fn(),
  } as unknown as Router;
}
