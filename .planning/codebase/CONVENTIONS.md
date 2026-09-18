---
last_mapped_commit: a182f1686a311eb759699d2d0c54ade92302f416
last_mapped_at: 2026-09-19
---
# Coding Conventions

**Analysis Date:** 2026-09-19

## Naming Patterns

### PHP (`php/app/`, `php/tool/`)

- **Files & classes:** PSR-4 autoloading with the `app\` namespace. File paths mirror namespaces, e.g. `app/adminapi/controller/promotion/Coupon.php` -> `app\adminapi\controller\promotion\Coupon`. Class names are `PascalCase` and match the file name.
  - Controllers: `Coupon`, `Order`, `Login` — no `Controller` suffix.
  - Services: `CouponService`, `UserService`.
  - Validators: `CouponValidate`.
  - Models: `Coupon`, `BaseModel`.
  - Jobs: `PrintJob`, `SmsJob`.
  - Traits: `OutputTrait`.
- **Methods:** `camelCase` (`getFilterResult`, `signin`, `checkAuthor`).
- **Properties:** Mixed. Newer code uses typed `camelCase` properties (`protected CouponService $couponService;`), older code uses snake_case (`protected $batchValidate = false;`).
- **Variables:** Mixed. Services tend toward `camelCase` (`$filterResult`, `$query`), while controllers often use `snake_case` (`$wechat_login`, `$show_oauth`).
- **Constants:** `UPPER_SNAKE_CASE` inside model classes (`SEND_RANGE_ALL`, `SEND_RANGE_MAP`).
- **Database columns:** `snake_case` (`coupon_id`, `min_order_amount`, `is_show`).
- **Global helper functions:** `snake_case` in `php/app/common.php` and `php/tool/` helpers (`convertUnderline`, `camelCase`, `isPasswordTooSimple`).

### TypeScript / Vue (`view/Tigshop-Admin/`, `view/Tigshop-Uniapp/`)

- **Files:**
  - Admin API modules & composables: `camelCase.ts` (`coupon.ts`, `useListRequest.ts`).
  - Admin view components: `PascalCase.vue` (`List.vue`, `Info.vue`, `Login.vue`) under lowercase domain folders (`views/promotion/coupon/`).
  - Admin reusable components: `PascalCase.vue` (`DialogForm.vue`, `TigInput.vue`) and some `kebab-case` directories (`pop-form/`, `svgIcon/`).
  - Uniapp pages: `index.vue`, `coupon.vue` under lowercase folders (`pages/coupon/`).
  - Uniapp components: mixed `kebab-case` (`format-price`, `loading-box`) and camelCase/PascalCase (`appUpdatePop`, `tig-qrcode`).
  - Type declarations: `.d.ts` files (`types/promotion/coupon.d.ts`, `types/coupon/coupon.d.ts`).
- **Functions:**
  - Composables: `useXxx` (`useListRequest`, `useConfigStore`).
  - API exports: `getCouponList`, `updateCouponFiled`, `batchSubmit`.
  - Event handlers: `onSearchSubmit`, `handleReceiveCoupon`, `loadFilter`.
- **Variables:** `camelCase` in TS/Vue (`couponList`, `filterParams`, `loading`).
- **Types/Interfaces:** `PascalCase` (`CouponFilterParams`, `CouponFilterResult`, `RequestConfig`).
- **Component names in templates:** Admin uses `PascalCase` (`<DialogForm>`, `<PopForm>`); Uniapp uses `kebab-case` (`<format-price>`, `<tig-button>`).

## Code Style

### Formatting

- Both frontend subsystems share the same Prettier configuration:
  - 4 spaces (`tabWidth: 4`).
  - `printWidth: 160`.
  - Double quotes.
  - No trailing commas (`trailingComma: "none"`).
  - Semicolons enabled.
  - Config files: `view/Tigshop-Admin/.prettierrc.json`, `view/Tigshop-Uniapp/.prettierrc.json`.
- `.editorconfig` at `view/Tigshop-Admin/.editorconfig` and `view/Tigshop-Uniapp/.editorconfig` enforces UTF-8, LF, 4-space indentation.

### Linting

- **Uniapp:** Uses a flat ESLint config at `view/Tigshop-Uniapp/eslint.config.js`:
  - `typescript-eslint/recommended`, `vue/flat/recommended`, Prettier integration.
  - `@typescript-eslint/no-explicit-any: off`.
  - `@typescript-eslint/no-unused-vars: ["warn", { argsIgnorePattern: "^_" }]`.
  - `vue/multi-word-component-names: off`.
  - `vue/html-self-closing` enforced for void/normal/component tags.
  - Globals for `uni`, `plus`, `wx`, `getApp`, etc.
- **Admin:** No project-level ESLint config file exists. The `lint` script in `view/Tigshop-Admin/package.json` runs `eslint . --ext .vue,.js,.jsx,.cjs,.mjs,.ts,.tsx,.cts,.mts --fix --ignore-path .gitignore` and relies on the installed preset packages (`@vue/eslint-config-typescript`, `@vue/eslint-config-prettier`).
- **PHP:** No `phpcs`, `php-cs-fixer`, `phpstan`, or `psalm` configuration found. Style is driven by ThinkPHP conventions and team habit.

### Strict Typing

- Admin `tsconfig.json` and Uniapp `tsconfig.json` both set `strict: true`.
- In practice the code uses `any` heavily; lint rules explicitly allow it in both frontends.
- PHP strict types are declared inconsistently:
  - `declare(strict_types=1);` in `php/app/BaseController.php`, `php/app/adminapi/AdminBaseController.php`.
  - `declare (strict_types = 1);` with spaces in `php/app/BaseController.php`.
  - Many files omit the declaration entirely.

### Indentation

- PHP files are mostly space-indented, but some files contain tab indentation (e.g. `php/app/service/common/BaseService.php` lines 70-72). Clean up mixed indentation when editing.

## Import Organization

No enforced import order is configured. The observed patterns are:

### PHP

1. Framework / vendor `use` statements (`think\App`, `think\Response`).
2. Cross-cutting utilities / traits (`traits\OutputTrait`, `utils\Time`).
3. Application classes (`app\service\...`, `app\model\...`, `app\validate\...`).
4. Custom exceptions (`exceptions\ApiException`).

Example from `php/app/adminapi/controller/promotion/Coupon.php`:

```php
use app\adminapi\AdminBaseController;
use app\service\admin\promotion\CouponService;
use app\service\admin\user\UserRankService;
use app\validate\promotion\CouponValidate;
use exceptions\ApiException;
use think\App;
use think\exception\ValidateException;
use think\facade\Db;
use think\Response;
```

### TypeScript / Vue

1. Framework imports (`vue`, `vue-router`, `pinia`).
2. Third-party component libraries (`element-plus`, `ant-design-vue`, `uview-plus`).
3. `@/` alias imports (API, stores, types, composables, utils, components).
4. Relative imports (rare; mostly avoided via `@/` aliases).
5. Styles imported at the bottom of `<script setup>` blocks when needed (`import "@/style/css/list.less";`).

Example from `view/Tigshop-Admin/src/views/promotion/coupon/List.vue`:

```typescript
import "@/style/css/list.less";
import { DialogForm } from "@/components/dialog";
import { PopForm } from "@/components/pop-form";
import { DeleteRecord, Switch, Pagination } from "@/components/list";
import { useConfigStore } from "@/store/config";
import { CouponFilterState, CouponFilterParams } from "@/types/promotion/coupon.d";
import { getCouponList, batchSubmit, updateCouponFiled, delCoupon } from "@/api/promotion/coupon";
import { SelectShop } from "@/components/select";
import { useListRequest } from "@/hooks/useListRequest";
```

### Path Aliases

- Admin: `"@/*": ["./*"]` with `baseUrl: "src"`; Vite alias `@` -> `./src` in `view/Tigshop-Admin/vite.config.ts`.
- Uniapp: `"@/*": ["./src/*"]` in `view/Tigshop-Uniapp/tsconfig.json`.

## Error Handling

### PHP

- Validation failures throw `think\exception\ValidateException`, which `php/app/ExceptionHandle.php` renders as JSON `code: 1001, message: <error>`.
- Business-rule errors throw `exceptions\ApiException` and are rendered with the exception code.
- Controllers return success/error JSON via `OutputTrait`:
  - `php/app/BaseController.php`: `success()`, `error()`, `output()`.
  - `php/tool/traits/OutputTrait.php`: `defaultOutput()` converts data to camelCase with `camelCase()` helper; `fatalOutput()` hides details in production (`app_debug=false`).
- Example from `php/app/adminapi/controller/promotion/Coupon.php`:

```php
if ($item->shop_id != request()->shopId) {
    throw new ApiException(/** LANG */'优惠券不存在');
}
return $this->success($item);
```

### Frontend

- **Admin:** `view/Tigshop-Admin/src/utils/request.ts` wraps Axios. It shows `message.error("登录已过期，请重新登录")` on 401/403, logs the user out, and rejects the promise. Composables such as `view/Tigshop-Admin/src/hooks/useListRequest.ts` catch errors and surface them with `message.error(error.message || '请求失败')`.
- **Uniapp:** `view/Tigshop-Uniapp/src/utils/request.ts` wraps `uni.request`. HTTP 401 redirects to login; other non-zero codes reject the response object. `view/Tigshop-Uniapp/src/App.vue` wraps initialization in `try/catch` and logs to `console.error`.
- Some catch blocks are empty (e.g. `view/Tigshop-Admin/src/store/config.ts` `updateConfig()`), which can swallow errors.

## Logging

- **PHP:** Uses ThinkPHP's built-in exception reporting (`parent::report()` in `php/app/ExceptionHandle.php`). No structured PSR-3 logger usage observed in application code.
- **Frontend:** Uses `console.log` / `console.error` for debugging. No structured logging library is configured. Example: `view/Tigshop-Admin/src/hooks/useListRequest.ts` contains a debug `console.log(filterParams.keyword, "：没用？")`.

## Comments

- **PHP:** Chinese docblocks are standard. Many files begin with a commercial copyright header. Example: `php/app/service/admin/promotion/CouponService.php`.
- **TypeScript/Vue:** Sparse comments, mostly Chinese inline notes. JSDoc/TSDoc is not used systematically; types are maintained in `.d.ts` files.

## Function Design

- **PHP:**
  - Controllers remain thin and delegate to services.
  - Services centralize query building in protected `filterQuery(array $filter)` methods, e.g. `CouponService::filterQuery()` in `php/app/service/admin/promotion/CouponService.php`.
  - Methods can be long; prefer splitting large `filterQuery` methods into smaller private helpers when adding features.
  - Use ThinkPHP's `Validate` classes for input rules; call `$this->validate()` or the `param_validate()` helper from `php/app/common.php`.
  - Type-hint new service methods (`array $filter`, `int $id`); older code often omits hints.
- **TypeScript:**
  - Composables return a bag of refs and functions. Example `view/Tigshop-Admin/src/hooks/useListRequest.ts` returns `listData`, `loading`, `total`, `selectedIds`, `filterParams`, `loadData`, etc.
  - API functions are thin wrappers around the request helper and return typed promises.
  - `script setup` is the standard SFC style in both frontends.

## Module Design

### PHP

- Domain-driven directory layout under `php/app/`:
  - `adminapi/controller/`, `api/controller/` — HTTP entry points.
  - `service/admin/`, `service/front/`, `service/common/` — business logic.
  - `model/` — think-orm models.
  - `validate/` — ThinkPHP validators.
  - `job/` — queue jobs.
  - `command/` — CLI commands.
- Shared helpers live in `php/app/common.php` and `php/tool/`.
- `php/app/BaseController.php`, `php/app/adminapi/AdminBaseController.php`, and `php/app/api/IndexBaseController.php` provide shared controller behavior.

### Admin (`view/Tigshop-Admin/`)

- `src/api/` — domain-organized API modules with named exports.
- `src/store/` — Pinia stores (`useConfigStore`, `useUserStore`). `src/store/store.ts` creates the Pinia instance.
- `src/hooks/` — reusable Vue composables.
- `src/components/` — reusable components.
  - `src/components/regGlobal.ts` globally registers Ant Design Vue / Element Plus wrappers.
  - `src/components/tig/index.ts` globally registers custom `Tig*` components.
  - Some components expose barrel re-exports, e.g. `src/components/dialog/index.ts`.
- `src/types/` — domain-organized `.d.ts` declaration files.
- `src/router/` — route definitions.
- `src/views/` — page components.

### Uniapp (`view/Tigshop-Uniapp/`)

- `src/pages/` — page components registered in `src/pages.json`.
- `src/api/` — domain-organized API modules.
- `src/store/` — Pinia stores.
- `src/components/` — reusable components.
- `src/types/` — `.d.ts` declaration files.
- `src/utils/` — helpers including `request.ts`, `permission.ts`, `init.ts`, `mixin.ts`.

## Anti-Patterns to Avoid

- **Creating a new Axios instance on every request.** `view/Tigshop-Admin/src/utils/request.ts` calls `createAxiosInstance()` and `setupInterceptors()` inside `request()` for each API call. Reuse a single instance and attach interceptors once.
- **Empty catch blocks.** `view/Tigshop-Admin/src/store/config.ts` swallows errors in `updateConfig()`. At minimum log or re-throw.
- **Mixed variable naming in PHP.** Pick `camelCase` or `snake_case` for local variables and stick with it.
- **Inconsistent `declare(strict_types=...)` usage.** Add a team standard and apply it across all new PHP files.
- **Heavy `any` usage.** Type new code specifically; use `unknown` when the shape is not guaranteed.

---

*Convention analysis: 2026-09-19*
