---
last_mapped_commit: a182f1686a311eb759699d2d0c54ade92302f416
last_mapped_at: 2026-09-19
---
<!-- refreshed: 2026-09-19 -->

# Architecture

**Analysis Date:** 2026-09-19

## System Overview

TigShop is a multi-subsystem, monorepo e-commerce platform. The PHP edition is the primary active codebase in this repository.

```text
┌─────────────────────────────────────────────────────────────────────────────┐
│                        Client Layer (Presentation)                           │
├─────────────────────────────┬─────────────────────────────┬─────────────────┤
│  Admin Dashboard SPA        │  Mobile Shop (Uniapp)       │  PC/H5 Shop     │
│  `view/Tigshop-Admin/`      │  `view/Tigshop-Uniapp/`     │  served by API  │
│  Vue3 + TS + Vite + Element │  Vue3 + Uniapp + Vite       │  (no Nuxt build │
│  Plus + Pinia               │  + Pinia + uview-plus       │  in this repo)  │
└──────────┬──────────────────┴──────────────┬──────────────┴────────┬────────┘
           │                                 │                        │
           │      REST / JSON over HTTP      │      REST / JSON       │
           │      `Authorization: Bearer`    │      over HTTP         │
           ▼                                 ▼                        ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                     PHP API Backend — ThinkPHP 8                             │
│                              `php/`                                          │
├──────────────┬──────────────────────────────┬───────────────────────────────┤
│  adminapi    │  api                         │  command / job / tool         │
│  `app/adminapi/`│  `app/api/`               │  `app/command/`               │
│  Back-office │  Front-office                │  `app/job/`                   │
│  management  │  customer/shop APIs          │  `tool/`                      │
└──────┬───────┴──────────────┬───────────────┴───────────────┬───────────────┘
       │                      │                                │
       ▼                      ▼                                ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│                     Service / Model / ORM Layer                              │
│           `app/service/`  →  `app/model/`  →  think-orm / MySQL              │
└─────────────────────────────────────────────────────────────────────────────┘
           │
           ▼
┌─────────────────────────────────────────────────────────────────────────────┐
│  Data & Infrastructure                                                       │
│  MySQL (primary DB) · Redis (cache + queue) · Local/Aliyun/COS file storage  │
└─────────────────────────────────────────────────────────────────────────────┘
```

Additional subsystems:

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

**Overall:** Server-side MVC extended with a service layer, plus separate single-page / multi-platform frontends that consume JSON APIs.

**Key Characteristics:**

- **Multi-app ThinkPHP 8:** One physical codebase hosts `adminapi` and `api` applications under `php/app/`. `php/config/app.php` maps path prefixes (`adminapi`, `api`, `pc`, `h5`, `mobile`, `app`) to the `api` app where appropriate.
- **Controller-Service-Model:** Controllers are thin; services own business rules and query construction; models own relations and data accessors.
- **JWT stateless auth:** Both admin and shop APIs use bearer tokens. Tokens are created/verified via service classes in `php/app/service/admin/authority/`.
- **Permission-by-route:** Admin routes append authority names (`authorityCheckAppendGroupName`, `authorityCheckSubPermissionName`) that `CheckAuthor` middleware resolves against the logged-in admin's permission list.
- **Cross-cutting output format:** All JSON responses share `{ code, message, data }` shaped by `traits\OutputTrait` (`php/tool/traits/OutputTrait.php`).
- **Camel-case conversion:** Controllers receive snake_case params and return camelCase JSON via helpers in `php/app/common.php`.

## Layers

**Presentation Layer (Frontends):**

- Purpose: Render the admin dashboard and mobile shop; call backend JSON APIs.
- Location: `view/Tigshop-Admin/`, `view/Tigshop-Uniapp/`
- Contains: Vue SFCs, Pinia stores, API clients, router configs, page components.
- Depends on: PHP API backend at runtime.
- Used by: Browser (admin), H5 / mini-program / App (uniapp).

**Controller Layer:**

- Purpose: Parse HTTP input, apply simple auth/shop checks, invoke services, format responses.
- Location: `php/app/adminapi/controller/`, `php/app/api/controller/`
- Contains: Classes extending `AdminBaseController` or `IndexBaseController`.
- Depends on: Services, validators, models.
- Used by: Frontend HTTP clients.

**Service Layer:**

- Purpose: Encapsulate business logic, filtering, pagination, transactions, and external integrations.
- Location: `php/app/service/admin/`, `php/app/service/front/`, `php/app/service/common/`
- Contains: Service classes; most admin services extend `app\service\common\BaseService`.
- Depends on: Models, cache, queue, tool utilities.
- Used by: Controllers, other services, jobs.

**Model / ORM Layer:**

- Purpose: Map database tables to objects, define relations, scopes, and accessors.
- Location: `php/app/model/`
- Contains: think-orm model classes; many extend `app\model\BaseModel`.
- Depends on: MySQL via think-orm.
- Used by: Services and controllers.

**Validation Layer:**

- Purpose: Centralize request validation rules and scenes.
- Location: `php/app/validate/`
- Contains: Validator classes invoked from controllers via `BaseController::validate()` or `param_validate()` helper.
- Depends on: ThinkPHP validation.
- Used by: Controllers.

**Cross-Cutting Layer:**

- Purpose: Auth, CORS, exception rendering, logging, queue, helpers.
- Location: `php/app/middleware/`, `php/app/adminapi/middleware/`, `php/app/api/middleware/`, `php/tool/`, `php/app/ExceptionHandle.php`, `php/app/Request.php`
- Contains: Middleware classes, exception handler, custom Request override, utility classes.
- Depends on: Framework, Redis, JWT config.
- Used by: All request paths.

## Data Flow

### Primary Admin API Request Path

1. **Entry:** Nginx/Apache forwards non-static requests to `php/public/index.php` (`php/public/router.php` for PHP built-in server).
2. **Bootstrap:** `index.php` loads Composer autoload and runs ThinkPHP HTTP app (`$http->run()`).
3. **Routing:** Multi-app routing resolves `/adminapi/...` to the `adminapi` app; route files in `php/app/adminapi/route/*.php` map paths like `product/brand/list` to `product.brand/list`.
4. **Middleware:** `php/app/adminapi/middleware.php` runs `JWT` → `AllowCrossDomain` → `Reptiles`. `JWT` skips whitelist paths (login, captcha, csrf) and validates the bearer token.
5. **Permission:** Route groups apply `CheckAuthor` middleware, which reads `authorityCheckAppendGroupName` / `authorityCheckSubPermissionName` and calls `AuthorityService::checkAuthor()`.
6. **Controller:** The matched controller method receives injected `App` and services, trims/filter input via `Request::only()` / `Request::all()`, and calls services.
7. **Service:** Executes business logic, builds filtered queries, handles pagination, updates models, enqueues jobs.
8. **Response:** Controller returns `$this->success([...])` or `$this->error(...)`, which uses `OutputTrait::defaultOutput()` to emit `{ code, message, data }` with camelCased data.

### Primary Shop API Request Path

1. **Entry:** Same `php/public/index.php`; `api` app is the default app (`php/config/app.php` `default_app => 'api'`).
2. **Routing:** `php/app/api/route/*.php` resolve paths like `user/address/list` to `user.address/list`.
3. **Middleware:** `php/app/api/middleware.php` runs `JWT` → `AllowCrossDomain` → `Reptiles`. Some route groups add `CheckLogin` middleware for actions that require a logged-in user.
4. **Controller:** Extends `IndexBaseController`; uses `request()->userId` populated by JWT middleware.
5. **Service / Model / Response:** Same service/model layer as admin; responses use the same `OutputTrait` format.

### Order Lifecycle Async Flow

1. Controller enqueues a job via `utils\TigQueue` (wrapper around think-queue).
2. think-queue pushes the job to Redis (default driver, `php/config/queue.php`).
3. `php think queue:work` or `queue:listen` pops jobs and dispatches to classes in `php/app/job/`.
4. `BaseJob` provides retry/attempt handling; concrete jobs implement `doJob()` actions.

## Key Abstractions

**BaseController / AdminBaseController / IndexBaseController:**

- Purpose: Shared request/response behavior for controllers.
- Examples: `php/app/BaseController.php`, `php/app/adminapi/AdminBaseController.php`, `php/app/api/IndexBaseController.php`
- Pattern: Template method + output trait.

**BaseService:**

- Purpose: Standard list/filter/count/sum operations.
- Examples: `php/app/service/common/BaseService.php`
- Pattern: Template method with overridable `filterQuery()`.

**BaseModel:**

- Purpose: Common model helpers (`getAll`, `getRow`, `getOne`, `getCol`).
- Examples: `php/app/model/BaseModel.php`
- Pattern: Active-record base class.

**OutputTrait:**

- Purpose: Enforce uniform JSON envelope and debug-aware fatal output.
- Examples: `php/tool/traits/OutputTrait.php`
- Pattern: Trait mixed into controllers and exception handler.

**Custom Request:**

- Purpose: Normalize input (trim, snake_case array keys, type casting, `sort_field`/`field` conversion).
- Examples: `php/app/Request.php`
- Pattern: Framework extension registered in `php/app/provider.php`.

## Entry Points

**HTTP API entry:**

- Location: `php/public/index.php`
- Triggers: All HTTP traffic to the API/backend.
- Responsibilities: Composer autoload, ThinkPHP bootstrap, multi-app dispatch, install redirect.

**Admin frontend entry:**

- Location: `view/Tigshop-Admin/src/main.ts`
- Triggers: Vite dev server or production build (`admin-dist/`).
- Responsibilities: Create Vue app, register Pinia, ElementPlus, router, global components.

**Uniapp frontend entry:**

- Location: `view/Tigshop-Uniapp/src/main.ts`
- Triggers: DCloud/uni-app CLI (`uni` / `vite-plugin-uni`).
- Responsibilities: Create SSR-capable Vue app, register Pinia, i18n, uview-plus, mixins.

**CLI entry:**

- Location: `php/think`
- Triggers: Console commands (`php think ...`).
- Responsibilities: ThinkPHP console bootstrap; registered commands in `php/config/console.php`.

**Queue worker entry:**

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

**What happens:** `php/app/middleware/Reptiles.php` contains commented-out AES decryption of a `Secret` header and a time-drift check.
**Why it's wrong:** The middleware currently does nothing but pass the request through, giving a false impression of request signing protection.
**Do this instead:** Either implement the `Secret` verification consistently (across admin and shop clients) or remove the middleware and its registration in `php/app/adminapi/middleware.php` / `php/app/api/middleware.php`.

### Mixed business logic in controllers

**What happens:** Some controllers directly call multiple services and build view-specific response shapes rather than delegating to a dedicated service or DTO assembler (e.g., `php/app/adminapi/controller/product/Product.php::config()`).
**Why it's wrong:** Controllers become hard to unit test and reuse across admin/shop contexts.
**Do this instead:** Move response assembly into a service method and keep controllers focused on input extraction and `$this->success()` / `$this->error()`.

### Direct model queries scattered in services

**What happens:** Services frequently call `Order::where(...)->count()` and `RefundApply::where(...)->sum(...)` inside loops to compute per-user aggregates (`php/app/service/admin/user/UserService.php::getFilterResult()`).
**Why it's wrong:** N+1-style aggregation causes performance degradation as user lists grow.
**Do this instead:** Use eager-loaded aggregates, sub-queries, or a dedicated statistics service/cache layer.

## Error Handling

**Strategy:** Exceptions are caught by `php/app/ExceptionHandle.php` and rendered as JSON using `OutputTrait`.

**Patterns:**

- Validation failures (`ValidateException`) → `code 1001` with the validation message.
- Business errors (`ApiException`) → the exception's code and message.
- Unexpected errors → `fatalOutput()`: generic message in production, full file/line/trace in debug mode (`APP_DEBUG=true`).
- Controllers generally use `$this->error()` for expected failures and let exceptions bubble to the handler.

## Cross-Cutting Concerns

**Logging:** ThinkPHP Monolog integration; admin operation logs via `log\AdminLog` (`php/tool/log/AdminLog.php`); order logs via `log\OrderLog` (`php/tool/log/OrderLog.php`).
**Validation:** ThinkPHP validators in `php/app/validate/` invoked by `BaseController::validate()` or `param_validate()` helper.
**Authentication:** JWT-based bearer tokens. Admin token service: `php/app/service/admin/authority/AccessTokenService.php`. User token service: `php/app/service/admin/user/UserService.php` (`getLoginToken`).
**Authorization:** Admin permissions are checked by `CheckAuthor` middleware using `AuthorityService` and the admin's `authList` injected at login.
**CORS:** `php/app/middleware/AllowCrossDomain.php` sets permissive `Access-Control-Allow-Origin: *` for API responses.
**File storage:** `php/config/filesystem.php` supports local runtime storage and public `/storage`; third-party SDKs (Aliyun OSS, QCloud COS) are available in `php/composer.json` for cloud storage.
**Queue:** Redis-backed think-queue with wrapper `utils\TigQueue` (`php/tool/utils/TigQueue.php`) and job base class `php/app/job/BaseJob.php`.

---

*Architecture analysis: 2026-09-19*
