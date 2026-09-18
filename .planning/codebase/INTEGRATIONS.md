---
last_mapped_commit: a182f1686a311eb759699d2d0c54ade92302f416
last_mapped_at: 2026-09-19
---
# External Integrations

**Analysis Date:** 2026-09-19

## APIs & External Services

**Payments:**

- WeChat Pay - JSAPI, Native (PC QR), H5, APP, and Mini Program payments
  - SDK/client: `w7corp/easywechat 6.7`
  - Implementation: `php/app/service/admin/pay/src/WechatPayService.php`
  - Auth: merchant mchid, API key, certificates configured via `php/config/shop.php` / admin setting `wechatPaySettings`
- Alipay - PC QR, H5, and APP payments
  - SDK/client: `alipaysdk/easysdk ^2.2`
  - Implementation: `php/app/service/admin/pay/src/AliPayService.php`
  - Auth: `alipayAppid`, `alipayRsaPrivateKey`, `alipayRsaPublicKey` (optionally separate mobile appid)
- PayPal - cross-border card/wallet payments
  - SDK/client: `paypal/paypal-server-sdk 0.6.0`
  - Implementation: `php/app/service/admin/pay/src/PayPalService.php`
  - Auth: `paypalClientId`, `paypalSecret`, `paypalCurrency`
- YaBandPay - cross-border WeChat/Alipay aggregation
  - Implementation: `php/app/service/admin/pay/src/YaBanPayService.php`
  - Auth: `yabandpayUid`, `yabandpaySecretKey`, `yabanpayCurrency`
- YunPay - alternative aggregator
  - Implementation: `php/app/service/admin/pay/src/YunPayService.php`
  - Auth: `yunpayUid`, `yunpaySecretKey`
- Offline/COD and balance payments - internal, no external SDK

**WeChat ecosystem:**

- WeChat Official Account OAuth and server-side message handling
  - SDK/client: `w7corp/easywechat 6.7`
  - Implementation: `php/app/service/admin/oauth/WechatOAuthService.php`
  - Auth: `wechatAppId`, `wechatAppSecret`, server token/secret
- WeChat Mini Program login, shipping info upload, and API calls
  - SDK/client: `w7corp/easywechat 6.7`
  - Implementation: `php/app/service/admin/oauth/MiniWechatService.php`
  - Auth: `wechatMiniProgramAppId`, `wechatMiniProgramSecret`
- WeChat Live room management (admin listing, manual refresh)
  - Implementation: `php/app/adminapi/controller/promotion/WechatLive.php`, `php/app/service/admin/promotion/WechatLiveService.php`

**Social login:**

- OAuth abstraction via `overtrue/socialite ^4.11`
  - Implementation: `php/app/api/controller/user/Oauth.php` (callback endpoint `/api/user/login/callback/:source`)

**Logistics:**

- 快递鸟 (KDNiao) - logistics tracking and electronic waybills
  - Implementation: `php/app/service/admin/logistics/src/KDNiaoService.php`
  - Auth: `kdniaoApiKey`, `kdniaoBusinessId`
  - Endpoints: `https://api.kdniao.com/api/dist` (track), `https://api.kdniao.com/api/EOrderService` (waybill)
- 快递100 - configuration placeholder only (`php/config/shop.php` `logistics.kd100`)

**Product collection:**

- OneBound/按邦 (1688/Taobao data collection) - configuration placeholder
  - Config keys: `oneboundKey`, `oneboundSecret` in `php/config/shop.php`

**Translation (configured but not wired):**

- Volcengine (ByteDance) translation SDK
  - SDK/client: `volcengine/volc-sdk-php ^1.0`
  - Config keys: `langVolcengineAccessKey`, `langVolcengineSecret` in admin config service
  - Note: dependency is present and config keys exist, but no app service implementation was found using it

## Data Storage

**Databases:**

- MySQL 5.7+ relational database
  - Connection: env vars `DB_HOST`, `DB_NAME`, `DB_USER`, `DB_PASS`, `DB_PORT` (see `php/.example.env`)
  - Client/ORM: ThinkORM 3.0 configured in `php/config/database.php`

**File Storage:**

- Local filesystem - default (`php/app/service/admin/file/src/Local.php`, `php/config/filesystem.php`)
- Alibaba Cloud OSS - production option (`php/app/service/admin/file/src/Oss.php`)
  - Auth: `storageOssAccessKeyId`, `storageOssAccessKeySecret`, `storageOssBucket`, `storageOssRegion`
- Tencent Cloud COS - dependency present (`qcloud/cos-sdk-v5`) and config exists, but implementation in `php/app/service/admin/file/FileStorage.php` is a placeholder (case 2 commented out)

**Caching:**

- Redis - primary cache and queue store (`php/config/cache.php`, `php/config/queue.php`)
- File cache - fallback (`php/config/cache.php`)

## Authentication & Identity

**Auth Provider:**

- Custom JWT-based authentication using `thans/tp-jwt-auth ^2.2` / `firebase/php-jwt ^6.8`
  - Config: `php/config/jwt.php`
  - Secret: `JWT_SECRET` env var (or RSA key pair for asymmetric signing)
  - Token mode: header, cookie, param

**Third-party identity:**

- WeChat OAuth (Official Account) and Mini Program `code2session`
- Generic OAuth callback via Socialite (`/api/user/login/callback/:source`)

## Monitoring & Observability

**Error Tracking:**

- None detected as a dedicated service; errors are logged via ThinkPHP Log facade

**Logs:**

- ThinkPHP file logging (`php/config/log.php`)
- Key integration events are explicitly logged, e.g. Alipay notify params in `php/app/service/admin/pay/src/AliPayService.php`

## CI/CD & Deployment

**Hosting:**

- Not configured in this repository; intended for self-hosted LEMP/ LNMP stack or Swoole server

**CI Pipeline:**

- None detected (no `.github/workflows/`, `.gitlab-ci.yml`, etc.)

**Deployment artifacts:**

- Admin dashboard builds to `admin-dist/` (`view/Tigshop-Admin/vite.config.ts`)
- Uniapp builds platform-specific bundles
- PC storefront is pre-built and committed as static Nuxt3 assets under `php/public/pc/`
- Mobile H5 storefront is pre-built and committed under `php/public/mobile/`

## Environment Configuration

**Required env vars (PHP backend, see `php/.example.env`):**

- `APP_DEBUG` - debug mode
- `JWT_SECRET` - JWT signing secret
- `DB_TYPE`, `DB_HOST`, `DB_NAME`, `DB_USER`, `DB_PASS`, `DB_PORT`, `DB_CHARSET`
- `REDIS_HOST`, `REDIS_PORT`, `REDIS_PASSWORD`, `REDIS_SELECT`
- `QUEUE_DEFAULT` - queue driver (default `redis`)

**Frontend env vars (names observed, values not inspected):**

- Admin: `VITE_BASE_URL`, `VITE_REQUEST_URL_PREFIX`, `VITE_BASE_DIR`, `VITE_NODE_ENV`, `VITE_IS_DEMO`, `VITE_DEFAULT_USER_NAME`, `VITE_DEFAULT_USER_PASSWORD`, `VITE_DEFAULT_STORE_NAME`, `VITE_DEFAULT_STORE_PASSWORD` (used in `view/Tigshop-Admin/src/utils/request.ts` and login view)

**Secrets location:**

- Backend secrets are loaded from `.env` (not committed)
- Payment certificates, OSS keys, and SMS credentials are stored in database-backed shop config and read via `utils\Config`
- Do not commit `.env` files or certificate files

## Webhooks & Callbacks

**Incoming:**

- Payment notify: `POST /api/order/pay/notify?payCode=<provider>`
  - Handler: `php/app/api/controller/order/Pay.php::notify()`
  - Dispatches to: `WechatPayService`, `AliPayService`, `PayPalService`, `YaBanPayService`, `YunPayService`
- Payment refund notify: `POST /api/order/pay/refundNotify?pay_code=<provider>`
  - Handler: `php/app/api/controller/order/Pay.php::refundNotify()`
- OAuth callback: `POST /api/user/login/callback/:source`
  - Handler: `php/app/api/controller/user/Oauth.php::callback()`
- WeChat server URL: `/api/user/login/wechat_server` (configured in `php/config/shop.php`)

**Outgoing:**

- Payment provider APIs, WeChat APIs, Alipay APIs, PayPal Orders/Refunds APIs
- KDNiao logistics APIs
- Alibaba Cloud OSS/Dysmsapi APIs
- PHPMailer SMTP/email servers
- Volcengine translation API (SDK present, usage not found)

---

*Integration audit: 2026-09-19*
