---
last_mapped_commit: a182f1686a311eb759699d2d0c54ade92302f416
last_mapped_at: 2026-09-19
---
# Testing Patterns

**Analysis Date:** 2026-09-19

## Test Framework

**This repository currently has no project-level tests.** No `*.test.*`, `*.spec.*`, `__tests__` directories, `phpunit.xml`, or E2E configuration files exist outside third-party `vendor/` or `node_modules/`.

The only testing-related infrastructure present is Vitest configuration in the admin frontend:

- **Runner:** Vitest `^0.34.0` (dev dependency in `view/Tigshop-Admin/package.json`).
- **Config:** `view/Tigshop-Admin/vitest.config.ts`.
- **Environment:** `jsdom`.
- **Test utilities:** `@vue/test-utils@^2.4.1` and `@types/jsdom@^21.1.1` are installed.

```typescript
// view/Tigshop-Admin/vitest.config.ts
import { fileURLToPath } from "node:url";
import { mergeConfig, defineConfig } from "vite";
import { configDefaults } from "vitest/config";
import viteConfig from "./vite.config";

export default mergeConfig(
  viteConfig,
  defineConfig({
    test: {
      environment: "jsdom",
      exclude: [...configDefaults.exclude, "e2e/*"],
      root: fileURLToPath(new URL("./", import.meta.url)),
      transformMode: {
        web: [/\.[jt]sx$/]
      }
    }
  })
);
```

### Run Commands (defined but with no tests to execute)

```bash

# Admin unit tests (Vitest)

cd view/Tigshop-Admin
npm run test:unit        # vitest
npm run test:unit -- --watch   # watch mode
npm run test:unit -- --coverage # coverage, if @vitest/coverage-v8 is added
```

### PHP

- No `phpunit.xml`, `phpunit.xml.dist`, or project test directory.
- `composer.json` `require-dev` only includes `symfony/var-dumper` and `topthink/think-trace`.
- No Composer test script is defined.

### Uniapp

- No test runner is configured.
- `@dcloudio/uni-automator` is installed as a dev dependency in `view/Tigshop-Uniapp/package.json`, but no automator config or test files exist.

## Test File Organization

**Current state:** no test files.

The admin `tsconfig.app.json` explicitly excludes a conventional test location, which implies the intended placement is co-located `__tests__` directories:

```json
// view/Tigshop-Admin/tsconfig.app.json
{
  "extends": "@vue/tsconfig/tsconfig.dom.json",
  "include": ["env.d.ts", "src/**/*", "src/**/*.vue"],
  "exclude": ["src/**/__tests__/*"]
}
```

### Recommended Layout

For the admin frontend, follow the pattern the tsconfig already expects:

```
view/Tigshop-Admin/src/
├── hooks/
│   └── __tests__/
│       └── useListRequest.spec.ts
├── api/
│   └── promotion/
│       └── __tests__/
│           └── coupon.spec.ts
└── components/
    └── dialog/
        └── __tests__/
            └── DialogForm.spec.ts
```

For PHP, add a project-level `php/tests/` directory and a `phpunit.xml` file alongside `composer.json`:

```
php/
├── tests/
│   ├── Unit/
│   │   └── service/
│   │       └── promotion/
│   │           └── CouponServiceTest.php
│   └── Feature/
│       └── api/
│           └── user/
│               └── LoginTest.php
└── phpunit.xml
```

## Test Structure

No existing tests to show. When adding Vitest tests, use the following pattern that matches the existing composable and API style:

```typescript
// Example for a new useListRequest test (not present in repo)
import { describe, it, expect, vi } from "vitest";
import { useListRequest } from "@/hooks/useListRequest";

vi.mock("@/store/config", () => ({
  useConfigStore: () => ({ get: () => 15 })
}));

describe("useListRequest", () => {
  it("resets filter params to defaults", async () => {
    const apiFunction = vi.fn().mockResolvedValue({ records: [], total: 0 });
    const { filterParams, resetParams } = useListRequest({
      apiFunction,
      defaultParams: { keyword: "" }
    });
    filterParams.keyword = "search";
    resetParams();
    expect(filterParams.keyword).toBe("");
  });
});
```

For PHP, use PHPUnit with the installed ThinkPHP framework. Example skeleton:

```php
// Example for a new CouponService test (not present in repo)
namespace tests\Unit\service\admin\promotion;

use app\service\admin\promotion\CouponService;
use PHPUnit\Framework\TestCase;

class CouponServiceTest extends TestCase
{
    public function testFilterQueryIncludesShopId(): void
    {
        $service = new CouponService();
        $reflection = new \ReflectionMethod($service, 'filterQuery');
        $reflection->setAccessible(true);
        $query = $reflection->invoke($service, ['shop_id' => 5]);
        $sql = $query->buildSql();
        $this->stringContainsString('`shop_id` = 5', $sql);
    }
}
```

## Mocking

**Current state:** no Vitest or PHPUnit mocks in application code.

The admin frontend does use HTTP mocking for development via `vite-plugin-mock`:

- Config in `view/Tigshop-Admin/vite.config.ts`: `mockPath: "./src/mock/"`.
- Mocks live in `view/Tigshop-Admin/src/mock/index.ts`.

This is **not** a test mock framework; it only stubs endpoints during `vite dev`.

### What to Mock in Tests

- **Admin:**
  - Mock `axios` / the request helper in `view/Tigshop-Admin/src/utils/request.ts` when testing API modules.
  - Mock `useConfigStore` from `view/Tigshop-Admin/src/store/config.ts` when testing composables that rely on page size or global config.
  - Mock Element Plus / Ant Design Vue components when mounting complex views with `@vue/test-utils`.
- **Uniapp:**
  - Mock `uni` global API when testing `view/Tigshop-Uniapp/src/utils/request.ts` or page components.
  - Mock Pinia stores (`useConfigStore`, `useUserStore`).
- **PHP:**
  - Mock ThinkPHP facades (`Db`, `Cache`, `Config`) and models when testing services in isolation.
  - Use an in-memory SQLite database for feature tests instead of mocking the ORM.

### What NOT to Mock

- Do not mock the request helper itself in E2E / integration tests.
- Do not mock the framework's `Validate` classes when testing validators; exercise them with real input arrays.

## Fixtures and Factories

**Current state:** none.

No test factories, seeders, or fixtures exist for any subsystem.

### Recommended Approach

- **PHP:** Use ThinkPHP migrations / seeders under `php/database/` and create factory classes in `php/tests/Factories/`.
- **Admin/Uniapp:** Create small fixture objects in `__tests__/fixtures/` folders, typed with the existing `.d.ts` interfaces (e.g. `CouponFilterResult`).

Example fixture:

```typescript
// view/Tigshop-Admin/src/api/promotion/__tests__/fixtures/coupon.ts
import type { CouponFilterResult } from "@/types/promotion/coupon.d";

export const couponFixture: CouponFilterResult = {
  couponId: 1,
  couponName: "Test Coupon",
  couponType: 1,
  isShow: true,
  couponMoney: 10,
  minOrderAmount: "100"
};
```

## Coverage

**Current state:** no coverage target or configuration.

- Vitest coverage is not configured in `view/Tigshop-Admin/vitest.config.ts`.
- To add coverage, install `@vitest/coverage-v8` and run:

```bash
cd view/Tigshop-Admin
npm install -D @vitest/coverage-v8
npm run test:unit -- --coverage
```

- PHP has no `phpunit.xml` coverage configuration.

## Test Types

### Unit Tests

- **Scope:** Pure functions, composables (`useListRequest`), API wrappers, validators, service methods.
- **Status:** none exist.

### Integration Tests

- **Scope:** Controller → service → model with a real database, or page component → API module with mocked HTTP.
- **Status:** none exist.

### E2E Tests

- **Status:** not used.
- Admin Vitest config excludes `e2e/*`, suggesting E2E tests may be added later (e.g. Playwright or Cypress), but no config is present.
- Uniapp `@dcloudio/uni-automator` could be used for mini-program E2E but is not configured.

## Common Patterns

No test patterns exist in the codebase. When tests are added, align with the existing code style:

- Use `describe` / `it` blocks for Vitest and PHPUnit test methods for PHP.
- Name tests after the behavior being verified (e.g. `it("returns empty list when keyword is blank")`).
- For async Vue tests, use `flushPromises` from `@vue/test-utils`.
- For PHP services that build queries via protected `filterQuery`, use reflection to invoke the protected method or extract query builders into testable public methods.

## Recommendations

1. **Start with the admin frontend** because Vitest and `@vue/test-utils` are already installed. Add the first test for `view/Tigshop-Admin/src/utils/request.ts` or `view/Tigshop-Admin/src/hooks/useListRequest.ts`.
2. **Add PHP PHPUnit** with a minimal `phpunit.xml` and a first test for a high-risk service such as `php/app/service/admin/promotion/CouponService.php`.
3. **Add Uniapp tests last**; the simplest path is unit-testing utilities (`view/Tigshop-Uniapp/src/utils/request.ts`) with a mocked `uni` global before investing in automator E2E.
4. **Do not commit vendor test suites.** `php/vendor/**/phpunit.xml` files belong to dependencies and should not be treated as project conventions.

---

*Testing analysis: 2026-09-19*
