---
last_mapped_commit: a182f1686a311eb759699d2d0c54ade92302f416
last_mapped_at: 2026-09-19
---
# Codebase Concerns

**Analysis Date:** 2026-09-19

## Tech Debt

### Committed Dependencies and Build Artifacts

- Issue: Third-party dependencies and compiled frontend bundles are committed to git instead of being generated at build/install time. There is no root `.gitignore`, and `php/.gitignore` does not exclude `vendor/`.
- Files:
  - `php/vendor/` (306 MB of Composer packages)
  - `php/package-lock.json`
  - `view/Tigshop-Admin/package-lock.json`
  - `view/Tigshop-Uniapp/package-lock.json`
  - `php/public/admin/` (15 MB pre-built admin SPA)
  - `php/public/pc/` (8.1 MB pre-built PC storefront)
  - `php/public/mobile/` (3.2 MB pre-built mobile H5)
- Impact: Bloated repository, impossible to audit dependency provenance, high risk of shipping outdated/vulnerable libraries, and merge conflicts on every build.
- Fix approach: Add a root `.gitignore` that excludes `vendor/`, `node_modules/`, lockfiles where they should be regenerated, and all `public/*` build outputs. Restore dependency installation via `composer install` and `npm ci` in the deployment pipeline. Keep only source maps/configs needed for build reproducibility.

### Empty Java Edition Subtree

- Issue: `java/` exists in the monorepo but only contains `java/敬请期待.md` (empty placeholder). The PHP and Java editions share the same root, yet the Java side is not built or maintained here.
- Files: `java/敬请期待.md`
- Impact: Confuses new contributors, clutters the repo root, and risks future changes being applied to the wrong edition.
- Fix approach: Either populate `java/` with its actual source or remove it from this repo into a separate repository. If it must stay, document the boundary clearly in `README.md`.

### Install Script Carries Deployment-Sensitive Operations

- Issue: `php/public/install/index.php` writes the runtime `.env` file directly, sets `chmod 0777` on it, and performs raw SQL with user input interpolated.
- Files: `php/public/install/index.php`
- Impact: A leftover install endpoint is a common attack vector; combined with world-writable `.env`, it allows configuration tampering.
- Fix approach: Move installation logic to a CLI command (`php think install`) executed by the operator, delete the web installer after first use, and write `.env` with `0600` permissions. Validate and escape all DB inputs with prepared statements.

## Known Bugs

### SQL Injection in Web Installer

- Symptoms: Installer constructs SQL by concatenating user-supplied database name, admin account, and other parameters.
- Files: `php/public/install/index.php:437`, `php/public/install/index.php:449`, `php/public/install/index.php:455`
- Trigger: Submitting `step=3` of the installer with a crafted `dbname` or `account` parameter.
- Workaround: Run installer only over a trusted local connection and delete `php/public/install/` immediately after installation.

### Debug Defaults Leak SQL in Production

- Symptoms: If `APP_DEBUG` is missing from `.env`, the database layer defaults to logging every SQL statement.
- Files: `php/config/database.php:56` (`'trigger_sql' => env('APP_DEBUG', true)`), `php/config/swoole.php:50` (`'enable' => env('APP_DEBUG', false)`)
- Trigger: Deploying without explicitly setting `APP_DEBUG=false`.
- Workaround: Always set `APP_DEBUG=false` in production `.env` before going live.

## Security Considerations

### Hardcoded JWT Signing Key

- Risk: Session tokens for both admin and storefront APIs are signed with a static, source-controlled key. Anyone with repository access can forge valid tokens for any user or admin.
- Files: `php/app/service/admin/authority/AccessTokenService.php:25`, `php/app/service/admin/authority/AccessTokenService.php:73`, `php/app/service/admin/authority/AccessTokenService.php:92`
- Current mitigation: Tokens are also checked against a Redis cache entry, but the cache key is derived from the same JWT payload, so a forged token can still pass if the attacker supplies a fresh UUID.
- Recommendations: Read the JWT key from an environment variable (`env('JWT_SECRET')` or `env('ACCESS_TOKEN_KEY')`) and rotate it on every deployment. Do not commit secrets. Consider using the existing `php/config/jwt.php` configuration consistently instead of the hardcoded class property.

### Hardcoded Default Credentials

- Risk: Out-of-the-box administrator accounts and demo passwords are baked into source files.
- Files:
  - `php/app/service/admin/account/AdminAccountService.php:242` (`password_hash('admin123321', PASSWORD_DEFAULT)`)
  - `php/public/install/index.php:451` (`$password_old = '$2y$10$KW/snmOoevmgubZFY9eOFeW3zsxQcJMnDmWEuDboVLm3.5VkG5BL6'`)
  - `php/.example.env:6` (`SECRET=342b229ae8aae1f6559b98eec9d75319`)
- Current mitigation: The install script hashes the admin password the user provides, but the fallback merchant-admin creation path uses the hardcoded password.
- Recommendations: Remove the hardcoded password path; require an explicit, strong initial password during installation. Generate a random `JWT_SECRET` at install time and never ship a sample secret.

### CORS Misconfiguration

- Risk: Cross-origin requests are allowed from any origin, including with credentials enabled, exposing the admin and API surfaces to CSRF-style attacks from malicious websites.
- Files: `php/app/middleware/AllowCrossDomain.php:26`, `php/app/middleware/AllowCrossDomain.php:45`, `php/public/install/index.php:13`
- Current mitigation: The commented-out allow-list logic shows the original intent was to restrict origins.
- Recommendations: Re-enable origin allow-listing driven by `config('app.allow_cross_domain')` and never return `Access-Control-Allow-Origin: *` when `Access-Control-Allow-Credentials: true`.

### Unvalidated File Uploads

- Risk: Generic file uploads do not enforce extension or MIME-type allow lists, relying only on ThinkPHP's `UploadedFile` metadata.
- Files:
  - `php/app/service/admin/file/FileStorage.php:42-52` (uses `getOriginalExtension()` without validation)
  - `php/app/adminapi/controller/setting/Config.php:736-760` (uploads WeChat PEM files to `runtime/certs/wechat/`)
  - `php/app/adminapi/controller/setting/GalleryVideoInfo.php:115-145` (video upload)
- Current mitigation: Image uploads in `php/app/service/admin/image/Image.php:57-59` check a hardcoded extension list.
- Recommendations: Apply a strict allow-list of extensions and MIME types in `FileStorage` and all upload controllers. Store uploaded files outside the web root or deny direct execution via web-server rules. Scan non-image uploads for executable content.

### Mass-Assignment Exposure

- Risk: Models do not declare `$fillable` or `$guarded`, and controllers frequently call `->save()` with the full request body after partial validation.
- Files: `php/app/model/BaseModel.php`, `php/app/model/**/*.php`, `php/app/service/admin/**/*Service.php`
- Current mitigation: ThinkPHP 8 enables field strict mode by default, but service-level code still passes request arrays directly to `save()`/`update()`.
- Recommendations: Define `$fillable` arrays in every model or explicitly whitelist fields in each service before persistence. Avoid `request()->all()` → `->save()` chains.

### Developer Scaffolding Endpoint

- Risk: `php/app/adminapi/controller/common/Tool.php` creates PHP source files on the server. While it is protected by admin JWT, it has no permission check beyond being logged in and writes files directly into `app/`.
- Files: `php/app/adminapi/controller/common/Tool.php`
- Current mitigation: No explicit route was found, but ThinkPHP auto-routing may still expose it under `/adminapi/common/tool/creat`.
- Recommendations: Remove the endpoint from production builds or guard it with a development-mode flag and explicit super-admin permission. Never allow runtime code generation in deployed environments.

## Performance Bottlenecks

### Large SQL Dump Files Committed

- Problem: Two full database seed files are stored in the repo and read by the installer.
- Files: `php/database/demo.sql` (18,295 lines), `php/database/pure.sql` (10,650 lines)
- Cause: Install-time seeding pulls entire schemas from disk and executes them through `mysqli_multi_query`.
- Improvement path: Split seed data into versioned migrations and seeders. Run them idempotently via a CLI tool rather than loading multi-megabyte SQL files in a single request.

### Synchronous Image/Video Upload to Cloud

- Problem: Uploads to OSS/COS are performed synchronously in the request handler.
- Files: `php/app/service/admin/image/src/Oss.php`, `php/app/service/admin/image/src/Cos.php`
- Cause: Large files block the PHP-FPM worker until the upstream object store responds.
- Improvement path: Accept uploads to local temp storage first, then queue cloud transfer via the existing `topthink/think-queue` worker. Return a pending URL and refresh it on completion.

## Fragile Areas

### Payment Provider Configuration

- Files: `php/app/service/admin/pay/src/AliPayService.php`, `php/app/service/admin/pay/src/WechatPayService.php`, `php/app/service/admin/pay/src/YunPayService.php`, `php/app/service/admin/pay/src/YaBanPayService.php`, `php/app/service/admin/pay/src/PayPalService.php`
- Why fragile: Payment secrets and certificates are stored in the database config table and written to `runtime/certs/wechat/`. A misconfigured `runtime/` path or permission issue breaks payments.
- Safe modification: Treat payment services as read-only for configuration; rotate certificates via the admin UI and verify file permissions. Never edit `runtime/certs/` manually.
- Test coverage: No automated tests for payment callback verification or certificate rotation were detected.

### License and Branding Enforcement

- Files: `README.md:68-70`, view copyright components such as `view/Tigshop-Uniapp/src/components/tig/tig-copyright/tig-copyright.vue`
- Why fragile: The project is Apache-2.0 but the README states that "Poweryed By Tigshop" branding must not be removed without purchasing authorization. Secondary developers may inadvertently violate licensing terms.
- Safe modification: Document the exact branding strings that must remain and the conditions under which they can be hidden. Keep a copy of the commercial agreement or authorization record for each deployment.
- Test coverage: No tests verify that required branding is present in rendered output.

## Scaling Limits

### Single-Node File Storage

- Current capacity: Local file uploads are stored under `php/public/` and served directly.
- Limit: Disk I/O and web-server throughput become the bottleneck; horizontal scaling requires copying uploaded assets between nodes.
- Scaling path: Move all user-generated content to object storage (OSS/COS) and serve it through a CDN. The codebase already has OSS/COS adapters but defaults to local storage.

### JWT Token Storage in Redis

- Current capacity: Every login creates a Redis key (`admin:adminId:uuid` or `app:appId:uuid`) with a 15-day TTL.
- Limit: Redis memory grows linearly with active sessions; there is no explicit session limit or rate limiting on login endpoints.
- Scaling path: Add token rotation with shorter access-token TTLs, enforce a maximum number of concurrent sessions per account, and use Redis eviction policies appropriate for session data.

## Dependencies at Risk

### Unpinned and Forked Packages

- Risk: Several backend dependencies use loose or dev-channel constraints, and critical auth packages are pulled from Gitee forks rather than Packagist.
- Files: `php/composer.json:36`, `php/composer.json:52-62`
- Impact:
  - `alipaysdk/openapi: *@dev` can resolve to any unstable commit.
  - `w7corp/easywechat: 6.7` is pinned but may be EOL; verify current supported branches.
  - `firebase/php-jwt` and `thans/tp-jwt-auth` are installed from `gitee.com/tigshop-work/*` forks, making security updates dependent on the fork maintainer.
- Migration plan: Switch to official Packagist releases for JWT and WeChat SDKs. Pin `alipaysdk/openapi` to a stable semantic version and subscribe to upstream security advisories.

### Frontend Dependencies Without Lockfile Discipline

- Risk: `package-lock.json` files are committed, but the root `.gitignore` is missing, and `.env.production` files are also committed in `view/Tigshop-Admin/` and `view/Tigshop-Uniapp/`.
- Files: `view/Tigshop-Admin/.env.production`, `view/Tigshop-Uniapp/.env.production`, `view/Tigshop-Admin/.gitignore`, `view/Tigshop-Uniapp/.gitignore`
- Impact: Production build secrets can leak through git history; frontend build artifacts are not reproducible across environments.
- Migration plan: Remove `.env.production` from git history, add `.env.production` to both `.gitignore` files, and inject environment variables at CI build time. Ensure `package-lock.json` is either committed consistently or generated in CI.

## Missing Critical Features

### Centralized Secret Management

- Problem: There is no single source of truth for secrets. JWT keys, payment secrets, cloud credentials, and database passwords are spread across `.env`, database config rows, source constants, and PEM files in `runtime/certs/`.
- Blocks: Secure multi-environment deployments, secret rotation, and compliance audits.

### Rate Limiting and Account Lockout

- Problem: Login, SMS, and installer endpoints do not appear to enforce rate limiting or account lockout.
- Blocks: Brute-force protection for admin and user accounts.

## Test Coverage Gaps

### Payment and Refund Flows

- What's not tested: Callback signature verification, idempotency of `paySuccess`, and refund state transitions.
- Files: `php/app/service/admin/pay/src/*.php`, `php/app/api/controller/order/Pay.php`
- Risk: A malformed or replayed payment notification could update order state incorrectly or create duplicate financial records.
- Priority: High

### File Upload Security

- What's not tested: Extension bypass, MIME spoofing, path traversal, and executable file uploads.
- Files: `php/app/service/admin/image/Image.php`, `php/app/service/admin/file/FileStorage.php`, `php/app/adminapi/controller/setting/Config.php`
- Risk: Remote code execution via uploaded PHP/Shell scripts if the web server executes files under `upload/`.
- Priority: High

### Authentication Token Lifecycle

- What's not tested: Token expiration, refresh-token rotation, concurrent session limits, and forged-token rejection.
- Files: `php/app/service/admin/authority/AccessTokenService.php`, `php/app/adminapi/middleware/JWT.php`, `php/app/api/middleware/JWT.php`
- Risk: The hardcoded key makes most of these tests moot until the key is externalized.
- Priority: High

---

*Concerns audit: 2026-09-19*
