---
last_mapped_commit: a182f1686a311eb759699d2d0c54ade92302f416
last_mapped_at: 2026-09-19
---
# Technology Stack

**Analysis Date:** 2026-09-19

## Languages

**Primary:**

- PHP 8.0+ - backend API and business logic (`php/app/`, `php/config/`)
- TypeScript - admin dashboard (`view/Tigshop-Admin/src/`)
- JavaScript/TypeScript - mobile multi-platform client (`view/Tigshop-Uniapp/src/`)

**Secondary:**

- Java - separate SpringBoot edition is planned but not implemented (`java/敬请期待.md` only)
- SCSS/Less - styling across frontends

## Runtime

**Environment:**

- PHP 8.0 or higher (`php/composer.json` requires `"php": ">=8.0.0"`)
- Optional Swoole coroutine runtime (`topthink/think-swoole ^4.0` in `php/composer.json`, configured in `php/config/swoole.php`)

**Package Manager:**

- Composer - PHP dependencies (`php/composer.json`)
- npm - frontend dependencies (`view/Tigshop-Admin/package.json`, `view/Tigshop-Uniapp/package.json`)
- Lockfile: `package-lock.json` present for admin and uniapp frontends; no `composer.lock` in `php/` - the `php/vendor/` directory is committed directly

## Frameworks

**Core (PHP backend):**

- ThinkPHP 8.0 - MVC/ORM/service framework (`topthink/framework ^8.0` in `php/composer.json`)
- ThinkORM 3.0 - database ORM (`topthink/think-orm ^3.0`)
- ThinkMultiApp 1.0 - multi-app routing (`topthink/think-multi-app ^1.0`)
- ThinkQueue 3.0 - Redis/database queue (`topthink/think-queue ^3.0`)
- ThinkFilesystem 2.0 - file abstraction (`topthink/think-filesystem ^2.0`)

**Admin frontend:**

- Vue 3.5.13 - UI framework
- Vite 5.4.14 - build tool and dev server
- Element Plus 2.6.0 - component library
- Pinia 2.1.4 - state management
- Vue Router 4.2.4 - routing
- Ant Design Vue 4.2.1 - additional component library

**Mobile frontend:**

- UniApp 3.0.0-alpha (DCloud `@dcloudio/uni-app` 3.0.0-4070520250711001) - Vue3-based multi-platform compiler
- Vue 3.4.21 - runtime
- uView Plus 3.4.20 - UI component library
- Pinia 2.2.0 - state management
- vue-i18n 9.14.5 - internationalization

**PC storefront (pre-built only):**

- Nuxt3 SSR build deployed as static assets under `php/public/pc/` (evidenced by `_nuxt/` build output and `200.html`)
- Source code for the PC storefront is not in this repository

**Testing:**

- Vitest 0.33.0 - unit testing in admin frontend (`view/Tigshop-Admin/vitest.config.ts`)
- `@vue/test-utils` 2.4.1 - Vue component testing

**Build/Dev:**

- Vite 5.x - admin and uniapp dev/build
- `npm-run-all` - script orchestration
- Prettier, ESLint - code formatting and linting

## Key Dependencies

**Critical backend:**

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

**Critical frontend (admin):**

- `vue ^3.5.13`, `vue-router ^4.2.4`, `pinia ^2.1.4`
- `element-plus ^2.6.0`, `ant-design-vue ^4.2.1`
- `axios ^1.5.1` - HTTP client
- `echarts ^5.5.0` - charts
- `@wangeditor/editor` - rich text editor
- `vuedraggable ^4.1.0` - drag-and-drop

**Critical frontend (uniapp):**

- `@dcloudio/uni-app` and platform packages (3.0.0-alpha)
- `uview-plus ^3.4.20`
- `uqrcodejs ^4.0.7` - QR code generation

## Configuration

**Environment:**

- PHP backend: copy `php/.example.env` to `.env` and set `[APP]`, `[JWT]`, `[DB]`, `[REDIS]`, `[QUEUE]` sections
- Frontend: environment files exist in `view/Tigshop-Admin/.env.production` and `view/Tigshop-Uniapp/.env.production` (contents not inspected - follow secret-handling policy)

**Application configuration:**

- ThinkPHP config files under `php/config/`: `app.php`, `database.php`, `cache.php`, `queue.php`, `filesystem.php`, `jwt.php`, `shop.php`, `verification.php`, etc.
- Admin frontend config: `view/Tigshop-Admin/vite.config.ts`, `view/Tigshop-Admin/tsconfig.json`
- Uniapp config: `view/Tigshop-Uniapp/vite.config.ts`, `view/Tigshop-Uniapp/src/manifest.json`, `view/Tigshop-Uniapp/src/pages.json`

**Build:**

- Admin: `vite build` outputs to `admin-dist/`; `npm run build` runs type-check + build-only
- Uniapp: `uni build -p <platform>` outputs per platform; supports H5, WeChat MP, Alipay, Baidu, JD, Kuaishou, Lark, QQ, Toutiao, XHS, QuickApp, iOS, Android, Harmony

## Platform Requirements

**Development:**

- PHP 8.0+
- Composer
- Node.js (compatible with Vite 5 / UniApp alpha toolchain)
- MySQL 5.7+
- Redis 5+ (used for cache, queue, session, JWT blacklist)

**Production:**

- Nginx reverse proxy / static file serving
- PHP-FPM or Swoole server
- MySQL 5.7+ relational store
- Redis for cache, queues, and token blacklist
- Optional object storage: Alibaba Cloud OSS or Tencent Cloud COS

---

*Stack analysis: 2026-09-19*
