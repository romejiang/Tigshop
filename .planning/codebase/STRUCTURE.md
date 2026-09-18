---
last_mapped_commit: a182f1686a311eb759699d2d0c54ade92302f416
last_mapped_at: 2026-09-19
---
# Codebase Structure

**Analysis Date:** 2026-09-19

## Directory Layout

```
/Users/stephen/Projects/202609/fastshop/
├── php/                        # PHP backend (ThinkPHP 8) — primary subsystem
│   ├── app/                    # Application code (multi-app)
│   │   ├── adminapi/           # Back-office REST API app
│   │   │   ├── controller/     # Admin controllers grouped by domain
│   │   │   ├── middleware/     # Admin middleware (JWT, CheckAuthor)
│   │   │   └── route/          # Admin route definitions
│   │   ├── api/                # Shop / customer REST API app
│   │   │   ├── controller/     # Shop controllers
│   │   │   ├── middleware/     # Shop middleware (JWT, CheckLogin)
│   │   │   ├── route/          # Shop route definitions
│   │   │   └── lang/           # API language packs
│   │   ├── command/            # ThinkPHP console commands
│   │   ├── job/                # Queue job classes
│   │   ├── middleware/         # Global middleware (CORS, Reptiles)
│   │   ├── model/              # think-orm models grouped by domain
│   │   ├── service/            # Business logic services
│   │   │   ├── admin/          # Admin-oriented services
│   │   │   ├── common/         # Shared services / base classes
│   │   │   └── front/          # Shop-front services
│   │   ├── validate/           # Request validators grouped by domain
│   │   ├── BaseController.php  # Shared controller base
│   │   ├── common.php          # Global helper functions
│   │   ├── EventHandle.php     # (not present; events in config/event.php)
│   │   ├── ExceptionHandle.php # Global exception renderer
│   │   ├── provider.php        # Container provider bindings
│   │   └── Request.php         # Custom Request override
│   ├── config/                 # ThinkPHP configuration files
│   ├── database/               # SQL dumps (demo.sql, pure.sql)
│   ├── public/                 # Web root
│   │   ├── index.php           # HTTP entry point
│   │   ├── router.php          # PHP dev-server router
│   │   ├── admin/              # Built admin SPA assets (index.html)
│   │   ├── mobile/             # Built mobile H5 assets
│   │   ├── pc/                 # Built PC assets
│   │   ├── install/            # Web installer
│   │   └── static/             # Public static assets
│   ├── route/                  # Global route file (mostly empty)
│   ├── runtime/                # Cache, logs, temp files (runtime)
│   ├── tool/                   # Cross-cutting helpers outside app namespace
│   │   ├── exceptions/         # ApiException
│   │   ├── log/                # AdminLog, OrderLog
│   │   ├── tig/                # Captcha assets, HTTP helper
│   │   ├── traits/             # OutputTrait
│   │   └── utils/              # Config, Excel, Time, Util, TigQueue, etc.
│   ├── vendor/                 # Composer dependencies (committed)
│   ├── view/                   # (empty README only)
│   ├── composer.json           # PHP dependencies
│   ├── think                   # ThinkPHP console entry
│   └── .example.env            # Example environment variables
├── view/                       # Frontend subsystems
│   ├── Tigshop-Admin/          # Vue3 + TS + Vite admin dashboard
│   │   ├── src/
│   │   │   ├── api/            # Axios API clients per domain
│   │   │   ├── components/     # Vue components + global registration
│   │   │   ├── hooks/          # Composition utilities
│   │   │   ├── layouts/        # Layout shells (base, blank, decorate)
│   │   │   ├── mock/           # Vite mock data
│   │   │   ├── router/         # Vue Router (constants + async)
│   │   │   ├── services/       # WebSocket helpers
│   │   │   ├── store/          # Pinia stores
│   │   │   ├── style/          # Global SCSS/LESS/CSS
│   │   │   ├── types/          # TypeScript declarations
│   │   │   ├── utils/          # Utilities (request.ts, authorize.ts, etc.)
│   │   │   ├── views/          # Page-level Vue SFCs
│   │   │   └── App.vue         # Root component
│   │   ├── public/             # Static public assets
│   │   ├── index.html          # HTML entry
│   │   ├── package.json        # NPM manifest
│   │   └── vite.config.ts      # Vite configuration
│   └── Tigshop-Uniapp/         # Uniapp mobile shop
│       ├── src/
│       │   ├── api/            # uni.request API clients per domain
│       │   ├── components/     # Vue components + page modules
│       │   ├── hooks/          # Composition utilities
│       │   ├── i18n/           # vue-i18n locales
│       │   ├── locale/         # Additional locale data
│       │   ├── pages/          # Uniapp pages + subPackages
│       │   ├── static/         # Static assets
│       │   ├── store/          # Pinia stores
│       │   ├── types/          # TypeScript declarations
│       │   ├── utils/          # Utilities (request.ts, init, etc.)
│       │   ├── App.vue         # App lifecycle
│       │   └── main.ts         # Entry
│       ├── pages.json          # Uniapp page/subPackage/tabBar config
│       ├── manifest.json       # Platform manifest
│       ├── package.json        # NPM manifest
│       └── vite.config.ts      # Vite configuration
├── java/                       # Java/SpringBoot edition placeholder
├── docs/                       # Offline documentation mirror (HTML)
├── README.md                   # Project readme
└── LICENSE                     # Apache-2.0
```

## Directory Purposes

**`php/app/adminapi/`:**

- Purpose: Back-office REST API application.
- Contains: Controllers, middleware, route files.
- Key files: `php/app/adminapi/AdminBaseController.php`, `php/app/adminapi/middleware.php`, `php/app/adminapi/route/*.php`.

**`php/app/api/`:**

- Purpose: Customer-facing REST API application.
- Contains: Controllers, middleware, route files, language packs.
- Key files: `php/app/api/IndexBaseController.php`, `php/app/api/middleware.php`, `php/app/api/route/*.php`.

**`php/app/service/`:**

- Purpose: Business logic and reusable query/computation logic.
- Contains: Service classes organized by consumer (`admin/`, `front/`, `common/`).
- Key files: `php/app/service/common/BaseService.php`.

**`php/app/model/`:**

- Purpose: think-orm entities and data access helpers.
- Contains: Domain-organized models; many extend `app\model\BaseModel`.
- Key files: `php/app/model/BaseModel.php`, `php/app/model/user/User.php`.

**`php/app/validate/`:**

- Purpose: Request validation rules.
- Contains: Validator classes mirroring the controller/service domain layout.
- Key files: `php/app/validate/user/UserValidate.php`, `php/app/validate/product/ProductValidate.php`.

**`php/tool/`:**

- Purpose: Cross-cutting utilities that do not belong to a single app.
- Contains: Exceptions, logging, queue wrapper, helpers, traits.
- Key files: `php/tool/traits/OutputTrait.php`, `php/tool/utils/TigQueue.php`, `php/tool/exceptions/ApiException.php`.

**`php/public/`:**

- Purpose: Web root and built frontend artifacts.
- Contains: Entry script, install wizard, built admin/mobile/pc bundles.
- Key files: `php/public/index.php`, `php/public/router.php`, `php/public/admin/index.html`, `php/public/mobile/index.html`.

**`php/config/`:**

- Purpose: ThinkPHP configuration.
- Contains: App, database, cache, queue, JWT, filesystem, route settings.
- Key files: `php/config/app.php`, `php/config/database.php`, `php/config/cache.php`, `php/config/queue.php`, `php/config/route.php`.

**`view/Tigshop-Admin/src/`:**

- Purpose: Admin dashboard source.
- Contains: API clients, components, views, router, stores, utilities.
- Key files: `view/Tigshop-Admin/src/main.ts`, `view/Tigshop-Admin/src/utils/request.ts`, `view/Tigshop-Admin/src/router/index.ts`.

**`view/Tigshop-Uniapp/src/`:**

- Purpose: Mobile shop source targeting H5 + mini-programs + App.
- Contains: Pages, components, API clients, stores, i18n.
- Key files: `view/Tigshop-Uniapp/src/main.ts`, `view/Tigshop-Uniapp/src/utils/request.ts`, `view/Tigshop-Uniapp/src/pages.json`.

## Key File Locations

**Entry Points:**

- `php/public/index.php` — HTTP API entry.
- `php/think` — ThinkPHP console entry.
- `view/Tigshop-Admin/src/main.ts` — Admin SPA entry.
- `view/Tigshop-Admin/index.html` — Admin HTML entry.
- `view/Tigshop-Uniapp/src/main.ts` — Uniapp entry.
- `view/Tigshop-Uniapp/src/App.vue` — Uniapp root lifecycle.

**Configuration:**

- `php/config/app.php` — app map, default app, CORS allow list, version flags.
- `php/config/database.php` — MySQL connection.
- `php/config/cache.php` — Redis/file cache.
- `php/config/queue.php` — Redis queue.
- `php/config/jwt.php` — JWT secret, TTL, refresh TTL.
- `php/config/route.php` — routing behavior.
- `php/composer.json` — PHP dependencies and autoload.
- `view/Tigshop-Admin/vite.config.ts` — Vite config for admin build.
- `view/Tigshop-Uniapp/vite.config.ts` — Vite config for uniapp build.
- `view/Tigshop-Uniapp/pages.json` — Uniapp page/subPackage/tabBar config.

**Core Logic:**

- `php/app/BaseController.php` — Shared controller base.
- `php/app/Request.php` — Custom request normalization.
- `php/app/ExceptionHandle.php` — Global exception rendering.
- `php/app/provider.php` — Container bindings.
- `php/app/common.php` — Global helper functions (camelCase, validation, etc.).
- `php/tool/traits/OutputTrait.php` — Uniform JSON response format.
- `php/tool/utils/Util.php` — General utilities.
- `php/app/service/common/BaseService.php` — Service base class.
- `php/app/model/BaseModel.php` — Model base class.

**Testing:**

- `view/Tigshop-Admin/package.json` — `test:unit` uses Vitest (`vitest` devDependency).
- No dedicated PHP test directories detected.

## Naming Conventions

**Files:**

- PHP classes: PascalCase matching class name, e.g., `Product.php`, `UserService.php`, `UserValidate.php`.
- Route files: lowercase matching module, e.g., `product.php`, `user.php`.
- Vue SFCs: PascalCase, e.g., `List.vue`, `Login.vue`.
- TS modules: camelCase, e.g., `request.ts`, `authorize.ts`.

**Directories:**

- PHP controllers/services/models/validators: plural domain names in lowercase, e.g., `product/`, `user/`, `order/`.
- Admin API route controllers resolve to `directory.controller/action/`: place controller classes under `php/app/adminapi/controller/{domain}/{Controller}.php` and reference them in `php/app/adminapi/route/{domain}.php` with `prefix('{domain}.{controller}/')`.
- Shop API route controllers resolve directly to `directory.controller/action`: place under `php/app/api/controller/{domain}/{Controller}.php` and reference as `domain.controller/action` in `php/app/api/route/{domain}.php`.
- Vue admin views: mirror route path under `view/Tigshop-Admin/src/views/{domain}/{feature}/`.
- Uniapp pages: `view/Tigshop-Uniapp/src/pages/{feature}/{page}.vue` and register in `pages.json`.

**Classes:**

- Controllers: PascalCase noun matching URL controller name, e.g., `class Product`, `class Login`.
- Services: PascalCase noun + `Service`, e.g., `ProductService`, `UserService`.
- Models: PascalCase noun, e.g., `Product`, `User`.
- Validators: PascalCase noun + `Validate`, e.g., `ProductValidate`.
- Middleware: PascalCase, e.g., `JWT`, `CheckAuthor`, `AllowCrossDomain`.

**Database tables:**

- Lowercase snake_case, e.g., `user`, `product`, `order`, `user_points_log`.
- Primary keys: `user_id`, `product_id`, `order_id`.

## Where to Add New Code

**New backend API feature (admin):**

- Route: `php/app/adminapi/route/{domain}.php`
- Controller: `php/app/adminapi/controller/{domain}/{Controller}.php`
- Service: `php/app/service/admin/{domain}/{Feature}Service.php`
- Model (if new entity): `php/app/model/{domain}/{Model}.php`
- Validator (if new input rules): `php/app/validate/{domain}/{Model}Validate.php`
- Middleware permission tag: append `authorityCheckAppendGroupName` / `authorityCheckSubPermissionName` on routes.

**New backend API feature (shop):**

- Route: `php/app/api/route/{domain}.php`
- Controller: `php/app/api/controller/{domain}/{Controller}.php`
- Service: reuse `php/app/service/admin/...` for shared logic or create `php/app/service/front/{domain}/{Feature}Service.php`.
- Model: reuse existing models in `php/app/model/`.

**New queue job:**

- Job class: `php/app/job/{Domain}/{JobName}Job.php`
- Extend `app\job\BaseJob` and implement a `doJob()` action.
- Enqueue via `utils\TigQueue` or `think\facade\Queue`.

**New console command:**

- Command class: `php/app/command/{CommandName}.php`
- Register in `php/config/console.php`.

**New admin UI page:**

- View: `view/Tigshop-Admin/src/views/{domain}/{feature}/{Page}.vue`
- Route: `view/Tigshop-Admin/src/router/asyncRoutes/admin/{domain}.ts`
- API client: `view/Tigshop-Admin/src/api/{domain}/{feature}.ts`
- Store (if shared state): `view/Tigshop-Admin/src/store/{name}.ts`

**New mobile page:**

- Page: `view/Tigshop-Uniapp/src/pages/{feature}/{page}.vue`
- Entry in `view/Tigshop-Uniapp/src/pages.json` (top-level or subPackage).
- API client: `view/Tigshop-Uniapp/src/api/{domain}/{feature}.ts`
- Store (if shared state): `view/Tigshop-Uniapp/src/store/{name}.ts`

**New shared utility:**

- PHP: `php/tool/utils/{Name}.php` (autoloaded via `tool/` PSR-0).
- Admin TS: `view/Tigshop-Admin/src/utils/{name}.ts`
- Uniapp TS: `view/Tigshop-Uniapp/src/utils/{name}.ts`

## Special Directories

**`php/vendor/`:**

- Purpose: Composer dependencies, including ThinkPHP framework and third-party SDKs.
- Generated: Yes (by Composer).
- Committed: Yes (not gitignored in this repo).
- Note: Do not edit directly; update via `composer.json` and `composer install/update`.

**`php/runtime/`:**

- Purpose: Logs, cache, temp files, session, and file-storage runtime directory.
- Generated: Yes.
- Committed: Typically no (check `.gitignore`).

**`php/public/admin/`, `php/public/mobile/`, `php/public/pc/`:**

- Purpose: Built frontend bundles deployed alongside the PHP backend.
- Generated: Yes (from `view/Tigshop-Admin` and `view/Tigshop-Uniapp` builds).
- Committed: Yes (the repo ships prebuilt assets).

**`php/public/install/`:**

- Purpose: Web-based installer wizard.
- Generated: No.
- Committed: Yes.

**`php/database/`:**

- Purpose: SQL dump files for initial/demo data.
- Generated: No.
- Committed: Yes (`demo.sql`, `pure.sql`).

**`docs/`:**

- Purpose: Offline HTML documentation mirror.
- Generated: Yes (from external doc source).
- Committed: Yes.
- Note: Not part of the runtime codebase; ignore for architecture changes.

**`java/`:**

- Purpose: Placeholder for the Java/SpringBoot edition.
- Generated: No.
- Committed: Yes (`敬请期待.md` only).

---

*Structure analysis: 2026-09-19*
