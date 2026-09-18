<!-- GSD:project-start source:PROJECT.md -->

## Project

**FastShop — 基于 Tigshop 的自有电商系统**

基于开源电商系统 Tigshop（PHP 版，ThinkPHP 8）部署并二次开发的国内实物零售商城。核心策略是**先部署上线、在真实运营中迭代细节**，而不是预先规划大量定制开发——运营中发现的改进点进入后续 milestone 处理。

**Core Value:** 商城在国内云服务器上稳定运行，并完成真实交易闭环：浏览商品 → 下单 → 微信支付 → 履约发货。

### Constraints

- **Tech stack**: PHP 版（ThinkPHP 8）— 用户明确选择，不考虑 Java 版
- **Licensing**: Apache-2.0，"Powered by Tigshop" 版权标识原则上需保留（购买授权可后台隐藏）
- **Payment**: 首发仅微信支付（商户号已就绪）
- **Region**: 国内云服务器 + 已备案域名，无跨境需求

<!-- GSD:project-end -->

<!-- GSD:stack-start source:codebase/STACK.md -->

## Technology Stack

## Languages

- PHP 8.0+ - backend API and business logic (`php/app/`, `php/config/`)
- TypeScript - admin dashboard (`view/Tigshop-Admin/src/`)
- JavaScript/TypeScript - mobile multi-platform client (`view/Tigshop-Uniapp/src/`)
- Java - separate SpringBoot edition is planned but not implemented (`java/敬请期待.md` only)
- SCSS/Less - styling across frontends

## Runtime

- PHP 8.0 or higher (`php/composer.json` requires `"php": ">=8.0.0"`)
- Optional Swoole coroutine runtime (`topthink/think-swoole ^4.0` in `php/composer.json`, configured in `php/config/swoole.php`)
- Composer - PHP dependencies (`php/composer.json`)
- npm - frontend dependencies (`view/Tigshop-Admin/package.json`, `view/Tigshop-Uniapp/package.json`)
- Lockfile: `package-lock.json` present for admin and uniapp frontends; no `composer.lock` in `php/` - the `php/vendor/` directory is committed directly

## Frameworks

- ThinkPHP 8.0 - MVC/ORM/service framework (`topthink/framework ^8.0` in `php/composer.json`)
- ThinkORM 3.0 - database ORM (`topthink/think-orm ^3.0`)
- ThinkMultiApp 1.0 - multi-app routing (`topthink/think-multi-app ^1.0`)
- ThinkQueue 3.0 - Redis/database queue (`topthink/think-queue ^3.0`)
- ThinkFilesystem 2.0 - file abstraction (`topthink/think-filesystem ^2.0`)
- Vue 3.5.13 - UI framework
- Vite 5.4.14 - build tool and dev server
- Element Plus 2.6.0 - component library
- Pinia 2.1.4 - state management
- Vue Router 4.2.4 - routing
- Ant Design Vue 4.2.1 - additional component library
- UniApp 3.0.0-alpha (DCloud `@dcloudio/uni-app` 3.0.0-4070520250711001) - Vue3-based multi-platform compiler
- Vue 3.4.21 - runtime
- uView Plus 3.4.20 - UI component library
- Pinia 2.2.0 - state management
- vue-i18n 9.14.5 - internationalization
- Nuxt3 SSR build deployed as static assets under `php/public/pc/` (evidenced by `_nuxt/` build output and `200.html`)
- Source code for the PC storefront is not in this repository
- Vitest 0.33.0 - unit testing in admin frontend (`view/Tigshop-Admin/vitest.config.ts`)
- `@vue/test-utils` 2.4.1 - Vue component testing
- Vite 5.x - admin and uniapp dev/build
- `npm-run-all` - script orchestration
- Prettier, ESLint - code formatting and linting

## Key Dependencies

- `topthink/framework ^8.0` - ThinkPHP core
- `topthink/think-orm ^3.0` - ORM and query builder
- `thans/tp-jwt-auth ^2.2` + `firebase/php-jwt ^6.8` - JWT authentication
- `w7corp/easywechat 6.7` - WeChat official account, mini program, and payment SDK
- `alipaysdk/easysdk ^2.2` + `alipaysdk/openapi *@dev` - Alipay payment and OpenAPI
- `paypal/paypal-server-sdk 0.6.0` - PayPal server SDK
- `alibabacloud/dysmsapi-20170525 2.0.24` - Alibaba Cloud SMS
- `aliyuncs/oss-sdk-php ^2.6` - Alibaba Cloud OSS file storage
- `qcloud/cos-sdk-v5 ^2.6` - Tencent Cloud COS file storage
- `phpmailer/phpmailer ^6.9` - email transport
- `phpoffice/phpspreadsheet 2.0` - Excel import/export
- `topthink/think-queue ^3.0` - queue worker (Redis/database)
- `topthink/think-swoole ^4.0` - optional Swoole runtime
- `volcengine/volc-sdk-php ^1.0` - Volcengine translation SDK (dependency present; not wired into app code)
- `overtrue/socialite ^4.11` - OAuth social login abstraction
- `vue ^3.5.13`, `vue-router ^4.2.4`, `pinia ^2.1.4`
- `element-plus ^2.6.0`, `ant-design-vue ^4.2.1`
- `axios ^1.5.1` - HTTP client
- `echarts ^5.5.0` - charts
- `@wangeditor/editor` - rich text editor
- `vuedraggable ^4.1.0` - drag-and-drop
- `@dcloudio/uni-app` and platform packages (3.0.0-alpha)
- `uview-plus ^3.4.20`
- `uqrcodejs ^4.0.7` - QR code generation

## Configuration

- PHP backend: copy `php/.example.env` to `.env` and set `[APP]`, `[JWT]`, `[DB]`, `[REDIS]`, `[QUEUE]` sections
- Frontend: environment files exist in `view/Tigshop-Admin/.env.production` and `view/Tigshop-Uniapp/.env.production` (contents not inspected - follow secret-handling policy)
- ThinkPHP config files under `php/config/`: `app.php`, `database.php`, `cache.php`, `queue.php`, `filesystem.php`, `jwt.php`, `shop.php`, `verification.php`, etc.
- Admin frontend config: `view/Tigshop-Admin/vite.config.ts`, `view/Tigshop-Admin/tsconfig.json`
- Uniapp config: `view/Tigshop-Uniapp/vite.config.ts`, `view/Tigshop-Uniapp/src/manifest.json`, `view/Tigshop-Uniapp/src/pages.json`
- Admin: `vite build` outputs to `admin-dist/`; `npm run build` runs type-check + build-only
- Uniapp: `uni build -p <platform>` outputs per platform; supports H5, WeChat MP, Alipay, Baidu, JD, Kuaishou, Lark, QQ, Toutiao, XHS, QuickApp, iOS, Android, Harmony

## Platform Requirements

- PHP 8.0+
- Composer
- Node.js (compatible with Vite 5 / UniApp alpha toolchain)
- MySQL 5.7+
- Redis 5+ (used for cache, queue, session, JWT blacklist)
- Nginx reverse proxy / static file serving
- PHP-FPM or Swoole server
- MySQL 5.7+ relational store
- Redis for cache, queues, and token blacklist
- Optional object storage: Alibaba Cloud OSS or Tencent Cloud COS

<!-- GSD:stack-end -->

<!-- GSD:conventions-start source:CONVENTIONS.md -->

## Conventions

## Naming Patterns

### PHP (`php/app/`, `php/tool/`)

- **Files & classes:** PSR-4 autoloading with the `app\` namespace. File paths mirror namespaces, e.g. `app/adminapi/controller/promotion/Coupon.php` -> `app\adminapi\controller\promotion\Coupon`. Class names are `PascalCase` and match the file name.
- **Methods:** `camelCase` (`getFilterResult`, `signin`, `checkAuthor`).
- **Properties:** Mixed. Newer code uses typed `camelCase` properties (`protected CouponService $couponService;`), older code uses snake_case (`protected $batchValidate = false;`).
- **Variables:** Mixed. Services tend toward `camelCase` (`$filterResult`, `$query`), while controllers often use `snake_case` (`$wechat_login`, `$show_oauth`).
- **Constants:** `UPPER_SNAKE_CASE` inside model classes (`SEND_RANGE_ALL`, `SEND_RANGE_MAP`).
- **Database columns:** `snake_case` (`coupon_id`, `min_order_amount`, `is_show`).
- **Global helper functions:** `snake_case` in `php/app/common.php` and `php/tool/` helpers (`convertUnderline`, `camelCase`, `isPasswordTooSimple`).

### TypeScript / Vue (`view/Tigshop-Admin/`, `view/Tigshop-Uniapp/`)

- **Files:**
- **Functions:**
- **Variables:** `camelCase` in TS/Vue (`couponList`, `filterParams`, `loading`).
- **Types/Interfaces:** `PascalCase` (`CouponFilterParams`, `CouponFilterResult`, `RequestConfig`).
- **Component names in templates:** Admin uses `PascalCase` (`<DialogForm>`, `<PopForm>`); Uniapp uses `kebab-case` (`<format-price>`, `<tig-button>`).

## Code Style

### Formatting

- Both frontend subsystems share the same Prettier configuration:
- `.editorconfig` at `view/Tigshop-Admin/.editorconfig` and `view/Tigshop-Uniapp/.editorconfig` enforces UTF-8, LF, 4-space indentation.

### Linting

- **Uniapp:** Uses a flat ESLint config at `view/Tigshop-Uniapp/eslint.config.js`:
- **Admin:** No project-level ESLint config file exists. The `lint` script in `view/Tigshop-Admin/package.json` runs `eslint . --ext .vue,.js,.jsx,.cjs,.mjs,.ts,.tsx,.cts,.mts --fix --ignore-path .gitignore` and relies on the installed preset packages (`@vue/eslint-config-typescript`, `@vue/eslint-config-prettier`).
- **PHP:** No `phpcs`, `php-cs-fixer`, `phpstan`, or `psalm` configuration found. Style is driven by ThinkPHP conventions and team habit.

### Strict Typing

- Admin `tsconfig.json` and Uniapp `tsconfig.json` both set `strict: true`.
- In practice the code uses `any` heavily; lint rules explicitly allow it in both frontends.
- PHP strict types are declared inconsistently:

### Indentation

- PHP files are mostly space-indented, but some files contain tab indentation (e.g. `php/app/service/common/BaseService.php` lines 70-72). Clean up mixed indentation when editing.

## Import Organization

### PHP

### TypeScript / Vue

### Path Aliases

- Admin: `"@/*": ["./*"]` with `baseUrl: "src"`; Vite alias `@` -> `./src` in `view/Tigshop-Admin/vite.config.ts`.
- Uniapp: `"@/*": ["./src/*"]` in `view/Tigshop-Uniapp/tsconfig.json`.

## Error Handling

### PHP

- Validation failures throw `think\exception\ValidateException`, which `php/app/ExceptionHandle.php` renders as JSON `code: 1001, message: <error>`.
- Business-rule errors throw `exceptions\ApiException` and are rendered with the exception code.
- Controllers return success/error JSON via `OutputTrait`:
- Example from `php/app/adminapi/controller/promotion/Coupon.php`:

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
- **TypeScript:**

## Module Design

### PHP

- Domain-driven directory layout under `php/app/`:
- Shared helpers live in `php/app/common.php` and `php/tool/`.
- `php/app/BaseController.php`, `php/app/adminapi/AdminBaseController.php`, and `php/app/api/IndexBaseController.php` provide shared controller behavior.

### Admin (`view/Tigshop-Admin/`)

- `src/api/` — domain-organized API modules with named exports.
- `src/store/` — Pinia stores (`useConfigStore`, `useUserStore`). `src/store/store.ts` creates the Pinia instance.
- `src/hooks/` — reusable Vue composables.
- `src/components/` — reusable components.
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

<!-- GSD:conventions-end -->

<!-- GSD:architecture-start source:ARCHITECTURE.md -->

## Architecture

## System Overview

```text

```

- `java/` — placeholder for a separate SpringBoot edition (`敬请期待.md`, empty).
- `docs/` — offline documentation mirror (HTML), not part of the runtime codebase.

## Component Responsibilities

| Component | Responsibility | File |
|-----------|----------------|------|
| HTTP entry | Bootstraps ThinkPHP, dispatches request to multi-app router | `php/public/index.php` |
| Admin API app | Back-office REST endpoints, RBAC, merchant/shop context | `php/app/adminapi/` |
| Shop API app | Customer-facing REST endpoints, cart, order, user, product | `php/app/api/` |
| Route definitions | Declares URL groups, HTTP verbs, controller prefixes, permission tags | `php/app/adminapi/route/*.php`, `php/app/api/route/*.php` |
| Controllers | Receive HTTP input, delegate to services, return JSON | `php/app/adminapi/controller/**/*.php`, `php/app/api/controller/**/*.php` |
| Services | Business logic, query builders, transactional orchestration | `php/app/service/**/*.php` |
| Models | think-orm entities, relations, accessors, scopes | `php/app/model/**/*.php` |
| Validators | Per-domain request validation rules | `php/app/validate/**/*.php` |
| Middleware | JWT auth, CORS, anti-reptile, admin permission check | `php/app/adminapi/middleware/`, `php/app/api/middleware/`, `php/app/middleware/` |
| Jobs | Async order lifecycle, SMS/email/wechat tasks | `php/app/job/**/*.php` |
| Tool helpers | Cross-cutting utilities, exceptions, logging, queue wrapper | `php/tool/**/*.php` |
| Admin SPA | Back-office UI, dynamic menus, route-driven CRUD views | `view/Tigshop-Admin/src/` |
| Mobile app | Cross-platform shop UI (H5 + mini-programs + App) | `view/Tigshop-Uniapp/src/` |

## Pattern Overview

- **Multi-app ThinkPHP 8:** One physical codebase hosts `adminapi` and `api` applications under `php/app/`. `php/config/app.php` maps path prefixes (`adminapi`, `api`, `pc`, `h5`, `mobile`, `app`) to the `api` app where appropriate.
- **Controller-Service-Model:** Controllers are thin; services own business rules and query construction; models own relations and data accessors.
- **JWT stateless auth:** Both admin and shop APIs use bearer tokens. Tokens are created/verified via service classes in `php/app/service/admin/authority/`.
- **Permission-by-route:** Admin routes append authority names (`authorityCheckAppendGroupName`, `authorityCheckSubPermissionName`) that `CheckAuthor` middleware resolves against the logged-in admin's permission list.
- **Cross-cutting output format:** All JSON responses share `{ code, message, data }` shaped by `traits\OutputTrait` (`php/tool/traits/OutputTrait.php`).
- **Camel-case conversion:** Controllers receive snake_case params and return camelCase JSON via helpers in `php/app/common.php`.

## Layers

- Purpose: Render the admin dashboard and mobile shop; call backend JSON APIs.
- Location: `view/Tigshop-Admin/`, `view/Tigshop-Uniapp/`
- Contains: Vue SFCs, Pinia stores, API clients, router configs, page components.
- Depends on: PHP API backend at runtime.
- Used by: Browser (admin), H5 / mini-program / App (uniapp).
- Purpose: Parse HTTP input, apply simple auth/shop checks, invoke services, format responses.
- Location: `php/app/adminapi/controller/`, `php/app/api/controller/`
- Contains: Classes extending `AdminBaseController` or `IndexBaseController`.
- Depends on: Services, validators, models.
- Used by: Frontend HTTP clients.
- Purpose: Encapsulate business logic, filtering, pagination, transactions, and external integrations.
- Location: `php/app/service/admin/`, `php/app/service/front/`, `php/app/service/common/`
- Contains: Service classes; most admin services extend `app\service\common\BaseService`.
- Depends on: Models, cache, queue, tool utilities.
- Used by: Controllers, other services, jobs.
- Purpose: Map database tables to objects, define relations, scopes, and accessors.
- Location: `php/app/model/`
- Contains: think-orm model classes; many extend `app\model\BaseModel`.
- Depends on: MySQL via think-orm.
- Used by: Services and controllers.
- Purpose: Centralize request validation rules and scenes.
- Location: `php/app/validate/`
- Contains: Validator classes invoked from controllers via `BaseController::validate()` or `param_validate()` helper.
- Depends on: ThinkPHP validation.
- Used by: Controllers.
- Purpose: Auth, CORS, exception rendering, logging, queue, helpers.
- Location: `php/app/middleware/`, `php/app/adminapi/middleware/`, `php/app/api/middleware/`, `php/tool/`, `php/app/ExceptionHandle.php`, `php/app/Request.php`
- Contains: Middleware classes, exception handler, custom Request override, utility classes.
- Depends on: Framework, Redis, JWT config.
- Used by: All request paths.

## Data Flow

### Primary Admin API Request Path

### Primary Shop API Request Path

### Order Lifecycle Async Flow

## Key Abstractions

- Purpose: Shared request/response behavior for controllers.
- Examples: `php/app/BaseController.php`, `php/app/adminapi/AdminBaseController.php`, `php/app/api/IndexBaseController.php`
- Pattern: Template method + output trait.
- Purpose: Standard list/filter/count/sum operations.
- Examples: `php/app/service/common/BaseService.php`
- Pattern: Template method with overridable `filterQuery()`.
- Purpose: Common model helpers (`getAll`, `getRow`, `getOne`, `getCol`).
- Examples: `php/app/model/BaseModel.php`
- Pattern: Active-record base class.
- Purpose: Enforce uniform JSON envelope and debug-aware fatal output.
- Examples: `php/tool/traits/OutputTrait.php`
- Pattern: Trait mixed into controllers and exception handler.
- Purpose: Normalize input (trim, snake_case array keys, type casting, `sort_field`/`field` conversion).
- Examples: `php/app/Request.php`
- Pattern: Framework extension registered in `php/app/provider.php`.

## Entry Points

- Location: `php/public/index.php`
- Triggers: All HTTP traffic to the API/backend.
- Responsibilities: Composer autoload, ThinkPHP bootstrap, multi-app dispatch, install redirect.
- Location: `view/Tigshop-Admin/src/main.ts`
- Triggers: Vite dev server or production build (`admin-dist/`).
- Responsibilities: Create Vue app, register Pinia, ElementPlus, router, global components.
- Location: `view/Tigshop-Uniapp/src/main.ts`
- Triggers: DCloud/uni-app CLI (`uni` / `vite-plugin-uni`).
- Responsibilities: Create SSR-capable Vue app, register Pinia, i18n, uview-plus, mixins.
- Location: `php/think`
- Triggers: Console commands (`php think ...`).
- Responsibilities: ThinkPHP console bootstrap; registered commands in `php/config/console.php`.
- Location: `php/think queue:work` / `php/think queue:listen`
- Triggers: Long-running worker or cron.
- Responsibilities: Consume Redis queue jobs and dispatch to `php/app/job/` classes.

## Architectural Constraints

- **Threading:** Standard PHP request/response model; no shared mutable request state. CLI queue workers and Swoole coroutine batch helper (`tig_batch_task()` in `php/app/common.php`) are used only when the Swoole extension is loaded and `IS_PRO` is enabled.
- **Global state:** `request()->userId`, `request()->shopId`, `request()->merchantId`, `request()->adminType`, `request()->authList` are set by middleware and read throughout controllers/services. Avoid overriding these outside middleware.
- **Multi-app routing rule:** Admin route paths must follow `directory/controller/action/` and resolve to `directory.controller/action/` (`php/app/adminapi/route/route.php`).
- **Route URL must match:** `php/config/route.php` sets `url_route_must => true` and `route_complete_match => true`.
- **Auth header coupling:** Admin client must send `Authorization: Bearer <token>` and `X-Client-Type: admin`. Shop client must send `Authorization: Bearer <token>` and `X-Client-Type` (one of `pc`, `wechat`, `miniProgram`, `h5`, `app`, etc.).
- **Circular imports:** Not detected; services depend on models and other services, but controllers depend on services, not vice versa.

## Anti-Patterns

### Dead / commented-out anti-reptile logic

### Mixed business logic in controllers

### Direct model queries scattered in services

## Error Handling

- Validation failures (`ValidateException`) → `code 1001` with the validation message.
- Business errors (`ApiException`) → the exception's code and message.
- Unexpected errors → `fatalOutput()`: generic message in production, full file/line/trace in debug mode (`APP_DEBUG=true`).
- Controllers generally use `$this->error()` for expected failures and let exceptions bubble to the handler.

## Cross-Cutting Concerns

<!-- GSD:architecture-end -->

<!-- GSD:skills-start source:skills/ -->

## Project Skills

No project skills found. Add skills to any of: `.claude/skills/`, `.agents/skills/`, `.cursor/skills/`, `.github/skills/`, or `.codex/skills/` with a `SKILL.md` index file.
<!-- GSD:skills-end -->

<!-- GSD:workflow-start source:GSD defaults -->

## GSD Workflow Enforcement

Before using Edit, Write, or other file-changing tools, start work through a GSD command so planning artifacts and execution context stay in sync.

Use these entry points:

- `/gsd-quick` for small fixes, doc updates, and ad-hoc tasks
- `/gsd-debug` for investigation and bug fixing
- `/gsd-execute-phase` for planned phase work

Do not make direct repo edits outside a GSD workflow unless the user explicitly asks to bypass it.
<!-- GSD:workflow-end -->

<!-- GSD:profile-start -->

## Developer Profile

> Profile not yet configured. Run `/gsd-profile-user` to generate your developer profile.
> This section is managed by `generate-claude-profile` -- do not edit manually.
<!-- GSD:profile-end -->
