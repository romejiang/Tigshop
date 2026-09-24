# FastShop 服务器部署手册（D-00 执行入口）

> 本手册是部署的唯一入口：所有服务器端操作均由**用户手工执行**（D-00），Claude 不直连生产。
> 每个章节 = 命令 + 预期输出 + 验证方法 + 回滚。命令/路径/键名照抄即可；口令示例一律以 `<请自行生成>` 占位，**任何密钥、AccessKey、数据库口令都不得写入本仓库的任何文件**。

## 0. 首屏警告与全链路总览

**最高危陷阱（P-01，先读再动手）：** 在服务器上，一切 compose 命令**必须显式钉死双文件**：

```bash
docker compose -f docker-compose.yml -f docker-compose.prod.yml <子命令>
```

`docker-compose.override.yml` 是本地开发配置（含宿主端口 3307/6380、`./php` 相对路径 bind mount、zz-dev.ini），它会随 rsync 一起被传上服务器。服务器上任何**不带 `-f`** 的 `docker compose up/down/logs` 都会按默认文件发现规则**自动合并它**，把本地开发形态静默套用到生产（数据库暴露宿主网络栈）。所有服务器脚本内部已钉死双文件（公共别名 `CF`，见 `scripts/lib/preflight.sh`）；你自己手工执行 compose 命令时也必须用同一写法。**服务器上永不裸跑 `docker compose`。**

**全链路顺序图（章节顺序即执行顺序，不可跳步）：**

```text
一次性控制台准备（OSS/CDN/证书，第 1 章）
  → DNS 配置（第 2 章；仅第 8 章 Caddy 依赖其生效，第 3–7 章服务器作业不等它）
  → 服务器 00-preflight 探测（第 3 章）
  → 本机 push-code 代码上传（第 4 章）
  → 本机 build-image.sh 镜像准备 + 服务器 env + 10-up 起栈（第 5 章）
  → 20-install 安装向导初始化数据库（第 6 章）
  → 30-verify 七项验证（第 7 章）
  → Caddyfile 追加 api 反代段并 reload——公网上线（第 8 章，最后才做）
  → 前端构建/OSS 上传/CDN 刷新（第 9 章）
  → 按 scripts/acceptance-checklist.md 做端到端验收
```

**为什么 Caddy 公网上线排在最后（安全顺序，CR-01）：** 安装向导在 `install.lock` 生成前对任何可达者开放。若先开公网反代再安装，「起栈完成 → 安装完成」之间 `/api/install/index?step=3` 对互联网无认证可达（nginx 的 `^~ /install` 只挡物理路径、挡不住 API 路由形态），且域名随证书签发进入 CT 日志即可被扫描器发现。把 Caddy reload 放到安装锁定之后，公网开放的那一刻系统已是成品形态——**安装向导从头到尾只曾在服务器回环上可达**。

**两个环境的分工：**「本机 Mac」= 你的开发机（构建前端、rsync 推代码、OSS/CDN 工具链）；「服务器」= 阿里云 ECS（Alibaba Cloud Linux 3，已装 Docker 26.1.3 + Compose v2.27.0，宿主机 Caddy 占 80/443 托管其他站点）。每章标题注明执行位置。

**脚本总表：**

| 脚本                                    | 执行位置 | 用途                                                                  |
| --------------------------------------- | -------- | --------------------------------------------------------------------- |
| `scripts/server/00-preflight.sh`        | 服务器   | 部署前环境只读探测（FAIL 级不过即拒绝继续）                           |
| `scripts/server/cf.sh`                  | 服务器   | compose 包装：双 -f 钉死 + 自动注入 .env.deploy（维护命令统一入口）   |
| `scripts/dev.sh`                        | 本机     | 本地开发环境单一入口：起栈 / 停栈 / 状态 / 日志 / 进容器（默认 `up`） |
| `scripts/push-code.sh`                  | 本机     | rsync 增量直传代码到服务器（先 `--dry-run` 预演）                     |
| `scripts/build-image.sh`                | 本机     | 交叉构建 PHP 成品镜像（linux/amd64）并 SSH 流传输到服务器             |
| `scripts/server/10-up.sh`               | 服务器   | 显式双 -f 构建并起栈五容器                                            |
| `scripts/server/20-install.sh`          | 服务器   | curl 驱动安装向导 step1→2→3 + 锁定校验                                |
| `scripts/server/30-verify.sh`           | 服务器   | 七项只读探针验证部署结果                                              |
| `scripts/build-admin.sh`                | 本机     | Admin 生产构建（守门断言先行）                                        |
| `scripts/build-h5.sh`                   | 本机     | H5 生产构建（守门断言先行）                                           |
| `scripts/build-mp-weixin.sh`            | 本机     | 微信小程序生产构建（守门断言 + 非法路径/体积/AppID 门）               |
| `scripts/oss-upload.sh`                 | 本机     | aliyun oss 增量同步产物到两个 bucket                                  |
| `scripts/cdn-refresh.sh`                | 本机     | aliyun CLI 刷新两个 CDN 加速域名                                      |
| `scripts/deploy-admin.sh`               | 本机     | Admin 一键发布：构建 → OSS 上传 → CDN 刷新                            |
| `scripts/deploy-h5.sh`                  | 本机     | H5 一键发布：构建 → OSS 上传 → CDN 刷新                               |
| `scripts/deploy-server.sh`              | 本机     | 服务器端一键更新：rsync 推送代码 + 重启 php/queue                     |
| `scripts/lib/preflight.sh`              | 被引用   | 公共函数库（`CF` 别名、必需变量/命令检查），不直接执行                |
| `scripts/server/caddy-api-snippet.conf` | 参考片段 | 第 8 章要追加进服务器 Caddyfile 的内容                                |
| `scripts/acceptance-checklist.md`       | 验收用   | 全部部署完成后逐条勾选的端到端清单                                    |

### 本地开发环境（本机，与部署链路无关）

与 `scripts/server/cf.sh` 对称：cf.sh 显式钉死生产双 `-f`，dev.sh 显式钉死本地 base（`docker-compose.yml`）+ 本地开发 override（`docker-compose.override.yml`）双 `-f`——override 是**有意合并**，不是默认识别。

- `./scripts/dev.sh` 或 `./scripts/dev.sh up` —— 起栈（已运行则幂等复用）：等 mysql healthy → 打印五容器状态表与 API 探针结果 → 末段打印本机访问入口（PC 根 / 后台 `/admin` / H5 `/mobile`）。
- `./scripts/dev.sh down` —— 停栈，保留 named volume（数据不丢，重跑 `up` 即恢复）。
- `./scripts/dev.sh status` —— 五容器状态表（等价 `ps`）。
- `./scripts/dev.sh logs` / `restart` / `exec ...` —— 参数原样透传 compose，脚本自身零副作用。

**红线：** `down -v`（等价 `down --volumes`）会连 named volume（`fastshop_mysql-data` / `fastshop_redis-data`）一起清除，本地库与上传文件全毁；且宿主 `php/.env` 与 `php/install.lock` 不在卷内，需一并删除才能重跑安装向导。脚本对此强制要求输入 `YES`，未确认即中止。

---

## 1. 一次性控制台准备（阿里云控制台，本机浏览器操作）

部署前的云端一次性配置。四项全部做完再进第 2 章。

### 1.1 OSS 两个 bucket 开启静态网站托管（P-09，四项一次做对）

对 `h5-shop-yang` 与 `admin-shop-yang` 两个 bucket **各做一次**（OSS 控制台 → bucket → 数据管理 → 静态页面）：

1. **默认首页** = `index.html`
2. **默认 404 页** = `index.html`（让所有路由都回到应用入口，SPA history 路由依赖此项）
3. **错误文档响应码** = `200`（最容易漏的一项。漏选时：深链刷新内容能渲染、但返回的是 **404 状态码**——CDN 缓存策略、监控告警、SEO/分享抓取全部被判为死链）
4. **子目录首页** = 不开通

- **验证方法：** 配置后留到第 9 章末统一实测（深链 `curl` 应返回 200 且内容为 index.html）；此处以控制台四项截图/逐项回看为准。
- **回滚：** 控制台随时可改回，无破坏性。

### 1.2 bucket ACL / CDN 回源鉴权核对（O3）

两个 bucket 二选一：ACL 设为**公共读**（静态站标准做法），或保持私有但在 CDN 侧开启 **OSS 回源鉴权**。不确定就先按公共读配置；后续第 9 章若出现回源 403/404，回本项检查。

### 1.3 CDN 两个加速域名 + 免费证书（P-05）

CDN 控制台创建（或复用）两个加速域名：

| 加速域名                           | 源站类型     | 源站                          |
| ---------------------------------- | ------------ | ----------------------------- |
| `h5.shop.everythingisnumber.cn`    | **OSS 域名** | `h5-shop-yang` 的 OSS 域名    |
| `admin.shop.everythingisnumber.cn` | **OSS 域名** | `admin-shop-yang` 的 OSS 域名 |

- 源站类型务必选「OSS 域名」（控制台默认会正确带出回源 Host；手工改过回源 Host 导致 404/403 时回查此处）。
- 加速区域选中国大陆（主域已备案，满足 CDN 备案要求）。
- 各挂一张**免费证书（个人测试证书）**：有效期**仅 3 个月**、每自然年限 20 张、**不支持自动续签**（CDN 侧免费证书自动续签已于 2023 年停止）。2 域名 × 4 次/年 = 8 张，在配额内零成本。
- **季度续期步骤（每 3 个月做一次）：** 证书控制台重新申请两张免费证书 → 审核签发后到 CDN 域名管理 → 证书配置 → 替换为新证书。
- **到期自查命令（本机执行）：**

```bash
echo | openssl s_client -servername h5.shop.everythingisnumber.cn -connect h5.shop.everythingisnumber.cn:443 2>/dev/null | openssl x509 -noout -dates
```

（把域名换成 `admin.shop.everythingisnumber.cn` 查另一张；`notAfter` 即到期日。）

- **验证方法：** CDN 域名列表状态为「运行中」；证书配置显示已挂载。
- **回滚：** 域名可停用/删除，证书可解绑，均无破坏性。

### 1.4 aliyun CLI 凭证（本项目统一走 profile `everything`）

本项目 OSS 上传（`oss-upload.sh`）与 CDN 刷新（`cdn-refresh.sh`）**统一使用 aliyun CLI 的 profile `everything`**——单一工具、单一账号体系；命令行只出现 profile 名，密钥由 CLI 配置体系管理。

- **确认**：`aliyun configure list` 里 `everything` 为 **Valid**（region cn-beijing）。
- **缺少时配置**：

```bash
aliyun configure --profile everything    # 填入本项目账号的 AccessKey ID / Secret，region 选 cn-beijing
```

- **说明**：本机 `~/.ossutilconfig` 属**其他项目的账号**（ossutil v1 不支持多 profile）——本项目凭证体系不依赖该文件；`aliyun` CLI 原生支持多 profile，各项目互不影响。

**安全提醒：** 部署用 AccessKey 曾以明文出现在对话中——**部署全部完成后**，请到阿里云控制台轮换该 AccessKey（见第 13 章）。

---

## 2. DNS 配置（你的 DNS 控制台）

| 记录                               | 类型  | 值                                          |
| ---------------------------------- | ----- | ------------------------------------------- |
| `api.shop.everythingisnumber.cn`   | A     | 服务器公网 IP                               |
| `h5.shop.everythingisnumber.cn`    | CNAME | 阿里云 CDN 为 h5 加速域名分配的 CNAME 值    |
| `admin.shop.everythingisnumber.cn` | CNAME | 阿里云 CDN 为 admin 加速域名分配的 CNAME 值 |

- **本章之后即可并行推进：** 第 3–7 章全部是服务器侧/本机侧作业，**不依赖 DNS 生效**——配好记录后不必等待，直接进第 3 章，DNS 传播时间与服务器作业天然重叠。只有第 8 章（Caddy）和第 9 章（前端实测）需要 DNS 已生效。
- **验证方法（本机执行，P-06 硬性前置——进第 8 章前必须满足）：**

```bash
dig +short api.shop.everythingisnumber.cn
```

必须返回你的**服务器公网 IP**；返回空或旧值说明未生效，等 DNS 传播后重查。**A 记录未生效前不要执行第 8 章**——Caddy 加了域名段但解析不到服务器，会持续签发失败重试（触发 Let's Encrypt 速率限制）。

- **回滚：** 删除记录即可。

---

## 3. 服务器环境 preflight（服务器）

SSH 登录服务器后执行只读探测（不改任何系统状态，可任意重跑）：

```bash
cd ~/fastshop 2>/dev/null || mkdir -p ~/fastshop && cd ~/fastshop
```

> 首次部署时 `~/fastshop` 里还没有脚本——把仓库里的 `scripts/server/00-preflight.sh` 与 `scripts/lib/preflight.sh` 先用任意方式放上去（如 `scp`），或直接照脚本输出项逐条人工核对；之后各轮部署直接跑脚本即可。

```bash
./scripts/server/00-preflight.sh
```

- **预期输出：** FAIL 级六项（docker ≥ 20 / compose v2 / 磁盘 ≥ 10G / 8080 空闲或是 fastshop 容器占用 / rsync 存在 / Caddy 运行中）全 `[ OK ]`，脚本末行打印「preflight 全部 FAIL 级检查通过」。WARN 级（Docker Hub 与 pecl.php.net 外网可达性、sudo 可用性）仅提示不阻断——外网 WARN 不影响默认路径（镜像在本机构建传输）；仅当打算用 `FASTSHOP_FORCE_BUILD=1` 在服务器本地构建时才需先配 registry mirror/加速器。
- **Caddy 探测输出请记下**：preflight 会打印 Caddy 配置文件路径（`--config` 参数）与托管方式（systemd 或直管）——第 8 章追加反代段时要用。
- **rsync 缺失的兜底（FAIL 项会提示）：**

```bash
sudo dnf install -y rsync
```

- **验证方法：** 退出码为 0（`echo $?`）。
- **回滚：** 只读脚本，无需回滚。

---

## 4. 代码上传（本机，push-code.sh）

**变量配置（一次写好，此后免 export）：** 在仓库根创建 `.env.local`（已被 `.gitignore` 的 `*.local` 与 rsync 的 `.env*` 排除双重覆盖——**不入 git、不上服务器**，仅本机脚本读取）：

```bash
cd /Users/stephen/Projects/202609/fastshop
cat > .env.local <<'EOF'
SERVER_HOST=<你的 SSH 别名或服务器 IP>
DEPLOY_USER=<SSH 登录用户>
EOF
chmod 600 .env.local
```

`push-code.sh` / `deploy-server.sh` / `build-image.sh` 会自动读取该文件；如需临时覆盖，仍可直接 `export SERVER_HOST=...`（已显式 export 的值优先于文件）。

**先预演、再实跑：**

```bash
./scripts/push-code.sh --dry-run
```

- **预期输出与验证：** 传输清单（stats）中**不得出现** `php/.env`、`php/install.lock`、`php/runtime/`、`php/public/storage/`——这些是服务器运行态文件（向导生成的配置、安装锁、日志缓存、用户上传的商品图），脚本内置排除清单已覆盖；同时确认无 `.git/`、`node_modules/`、`.env*`。确认无误后实跑：

```bash
./scripts/push-code.sh
```

- **前置自检：** 脚本会先 ssh 探测对端 rsync 与 docker 可用，失败即提示先回第 3 章跑 `00-preflight.sh`。
- **本版不做删除式同步**（不清理服务器上本地已删除的文件），防止误删运行态。未来若引入删除式同步，上述排除清单必须原样保留。
- **回滚：** 本脚本幂等可重跑；误传时 git 检出旧版本后重新推送即可。

---

## 5. 服务器 env 与起栈（服务器，10-up.sh）

**第 0 步：镜像准备（本机 Mac 执行，服务器零编译）**

```bash
./scripts/build-image.sh
```

`SERVER_HOST`/`DEPLOY_USER` 复用第 4 章的 export 注入，不要写进任何文件。

- **原理：** 本机 Mac 用 buildx 交叉构建 linux/amd64 成品镜像，`docker save | gzip` 经 SSH 流到服务器 `gunzip | docker load`，服务器全程零编译。
- **预期输出与验证：** 脚本末行提示后到服务器执行 `docker images | grep fastshop-php`，应见 `fastshop-php:8.3-fpm-redis6.3.0`。
- **耗时提示：** 首次构建数分钟、传输视上行带宽；镜像层缓存，重跑仅传差异层。

**第一步：创建 `.env.deploy`**（在服务器 `~/fastshop` 下；该文件**永不入 git**，且 push-code 的 `.env*` 排除规则天然不上传、不覆盖）：

```bash
cd ~/fastshop
umask 077   # 随后创建的文件默认 600
cat > .env.deploy <<'EOF'
DB_ROOT_PASSWORD=<PASSWORD>
DB_PASSWORD=<PASSWORD>
REDIS_PASSWORD=<PASSWORD>
HTTP_PORT=8080
DEPLOY_ROOT=$HOME/fastshop
ADMIN_USER=admin
ADMIN_PASS=<PASSWORD>
EOF
chmod 600 .env.deploy
```

- 强口令生成建议：`openssl rand -base64 24`（三个口令与后台管理员密码各生成一个，互不相同；base64 字符集不含双引号/反斜线，可安全通过安装脚本守门）。
- 七变量含义：`DB_ROOT_PASSWORD` / `DB_PASSWORD`（MySQL root 与 tigshop 应用账号）、`REDIS_PASSWORD`（Redis requirepass）、`HTTP_PORT`（nginx 回环端口，默认 8080）、`DEPLOY_ROOT`（部署目录）、`ADMIN_USER` / `ADMIN_PASS`（第 6 章安装向导的后台管理员初始账号）。**管理员密码写在这里而不是命令行内联——内联赋值会留在 shell 历史里。**
- **MySQL 口令为「首初始化生效」（IN-07）：** `DB_ROOT_PASSWORD`/`DB_PASSWORD` 只在 MySQL 数据卷**首次创建**时定型；之后改 `.env.deploy` 不会改库口令（`10-up.sh` 重跑幂等、不重置数据）。改口令需进容器 `ALTER USER` 或全新重建（`down -v` 后重跑起栈+安装）。`REDIS_PASSWORD` 相反——requirepass 随容器重启即生效。

**第二步：注入环境变量并起栈：**

```bash
set -a; source .env.deploy; set +a
./scripts/server/10-up.sh
```

- **前置与防护（脚本内置）：** 三个数据库/Redis 口令缺失即拒绝执行；`docker-compose.prod.yml` 缺失即提示先回第 4 章推代码；起栈前先跑 `config` 预检，检出本地 override 痕迹（3307/6380 端口或 zz-dev.ini）即拒绝起栈（P-01 双保险）。服务器无预构建镜像时 10-up.sh 拒绝执行并提示先在本机执行 scripts/build-image.sh；`FASTSHOP_FORCE_BUILD=1` 仅供已配 registry mirror/加速器的环境回退服务器本地构建。
- **预期输出：** `[ OK ] override 未混入（P-01 预检通过，双 -f 钉死生效）` → `[ OK ] 预构建镜像 fastshop-php:8.3-fpm-redis6.3.0 已存在——服务器零编译起栈` → `[ OK ] mysql healthy` → **五容器状态表**（nginx / php / queue / mysql / redis）→ `[ OK ] php/runtime 与 php/public/storage 已属 www-data(33:33)`。
- **权限段说明（为什么必须 chown）：** Linux 服务器 bind mount 没有 macOS Docker Desktop 的所有权虚拟化——php-fpm 以容器内 www-data（uid/gid 33）身份写运行日志/缓存（`php/runtime`）与用户上传文件（`php/public/storage`），首跑前必须把两目录属主交给 33:33。两目录已在 push-code 排除清单中，chown 不影响后续代码同步。
- **已知预期现象：** queue 容器在安装完成（第 6 章）前可能 crash-loop，属正常——Phase 1 已实证安装后自愈，无需处理。
- **验证方法：** 脚本退出码 0 且五容器状态表全部为 running（queue 可能 Restarting，预期内）。
- **回滚：** `docker compose -f docker-compose.yml -f docker-compose.prod.yml down`（全新库、确认无数据要保留时可用 `down -v` 连数据卷一起清掉重来）。

---

## 6. 安装向导（服务器，20-install.sh）

**前置：** 第 5 章完成，安装所需四容器（nginx/php/mysql/redis）在跑。**queue 容器此时通常处于 crash-loop（Restarting）状态，属预期**——安装完成前没有 `php/.env`，脚本末尾会自动重启它完成自愈，跑 `30-verify.sh` 时五容器应全为 running。管理员账号密码已在第 5 章写入 `.env.deploy`——**同一 shell 重新注入后**直接跑脚本（口令不进命令行、不进 shell 历史）：

```bash
cd ~/fastshop
set -a; source .env.deploy; set +a
./scripts/server/20-install.sh
```

- **幂等：** 检测到 `php/.env` 或 `php/install.lock` 已存在即提示「已安装」并零退出，重跑安全。
- **安装期权限行为（脚本自动完成，了解即可）：** 向导以容器 www-data(33) 身份在 `php/` 根写 `install.lock`，且 step2 会硬检测 `/public` 与 `/runtime` 可写——脚本先把 `php/` 与 `php/public` 属主临时调整为 www-data(33)，并做**三条容器内可写性自检**（显式 `--user www-data`，避免 exec 默认 root 绕过权限位造成的恒真假象）；任一不过即按提示回第 5 章重跑 `10-up.sh` 权限段。向导完成后脚本**自动收回** `php/` 与 `php/public` 属主（`php/runtime`、`php/public/storage` 保持 33:33 不动，运行期写入需要），并把 `php/.env` 权限收紧为 600（含 DB/Redis 口令与 JWT 密钥）。
- **预期输出：** `[ OK ] step1 协议页通过` → `[INFO] swoole 扩展未安装（提示项：php-fpm 模式不需要 think-swoole，不受影响）` → `[ OK ] step2 环境检测全过（swoole 提示项除外）` → `[ OK ] step3 安装完成（pure.sql 导入，管理员账号 admin）` → 权限收回 → `install.lock 存在` → `.env REDIS 口令行非空（P-08）` → `.env DEBUG = false（D-17）` → `.env 权限收紧为 600` → `queue 容器已重启（安装前 crash-loop 属预期，现已自愈）`，末行「安装完成并已锁定」。**step2 的 17 项里 swoole 一项显示「未安装」属正常**——think-swoole 仅在启用 swoole 运行时才需要，php-fpm 模式不依赖它（Phase 1 本地安装同样未装且全流程走通），脚本按提示项放行。
- **验证方法：** 退出码 0；且 `curl -s http://127.0.0.1:8080/api/install/index?step=1` 返回内容含「已安装」。
- **回滚（全新库场景）：** 删除 `php/.env` 与 `php/install.lock` 后可重跑本脚本；如需连库一起重来，先执行第 5 章回滚（`down -v`）再起栈。

---

## 7. 部署验证（服务器，30-verify.sh）

```bash
cd ~/fastshop
set -a; source .env.deploy; set +a   # redis/mysql 探针需要 REDIS_PASSWORD/DB_PASSWORD
./scripts/server/30-verify.sh
```

**七项全 PASS 的判定标准：** ① 五容器 running ② shop API `/api/common/config/base` 返回 `code:0` ③ 安装向导重访返回「已安装」（install.lock 守卫生效）④ `/install/index.php` 返回 404（生产 nginx 屏蔽生效）⑤ redis-cli 认证 ping 得 PONG ⑥ mysql 表计数 > 100（pure.sql 基线 167 张）⑦ queue 日志尾部目测无持续报错。

- **预期输出：** 末行「七项验证全部 PASS——后端链路就绪」。本章全部为**服务器回环**（127.0.0.1:8080）探针，此时公网尚未开放。
- **超时关单（队列）端到端观察法**在 `scripts/acceptance-checklist.md` 的「队列与防护」组逐条执行（后台把超时未支付自动取消设 1 分钟 → H5 下单不支付 → 观察 queue 日志 `OrderCancelJob` 消费）——该项需要前端上线后做，收到验收阶段再执行。
- **回滚：** 只读脚本，无需回滚；未全 PASS 按输出的 [FAIL] 项对照第 12 章排查。

---

## 8. Caddy 追加 api 反代段（服务器，公网上线）

**这是把后端暴露到公网的一步——故意排在安装锁定之后（见第 0 章 CR-01 说明）。**

**前置（两个都必须满足）：**

1. DNS A 记录已生效——本机 `dig +short api.shop.everythingisnumber.cn` 返回服务器公网 IP（P-06）。
2. 第 5–7 章已完成：栈在跑、`php/install.lock` 存在（安装向导已对任何人关闭）。

**操作：** 把 `scripts/server/caddy-api-snippet.conf` 的正文段（如下）**追加**到服务器 Caddyfile 末尾——只追加，**不改、不删任何既有站点段**（同机还跑着 fastcrm 等生产站点）。Caddyfile 路径用第 3 章 preflight 探测到的 `--config` 值：

```caddyfile
api.shop.everythingisnumber.cn {
    reverse_proxy 127.0.0.1:8080
}
```

**先生效前校验，再零停机 reload（两分支按 preflight 探测到的托管方式选一）：**

```bash
sudo caddy validate --config <Caddyfile路径>     # 校验通过再 reload
sudo caddy reload --config <Caddyfile路径>       # 分支一：直接指定配置
sudo systemctl reload caddy                      # 分支二：systemd 托管
```

域名段出现即自动 HTTPS：Caddy 向 Let's Encrypt 自动签发并续期，HTTP 自动跳 HTTPS。

- **预期输出：** `validate` 无报错；`reload` 无报错；证书数秒内自动签发。
- **验证方法（本机执行，此时必须为 200）：**

```bash
curl -s -o /dev/null -w '%{http_code}\n' https://api.shop.everythingisnumber.cn/api/common/config/base   # 状态码，必须 200
curl -v -o /dev/null https://api.shop.everythingisnumber.cn/api/common/config/base   # 查看证书链（subject/issuer）
```

栈已起、已安装，第一个命令必须返回 **200**；第二个命令输出含有效证书链（subject/issuer 正常、curl 无证书报错）。若 502：回第 5 章查容器状态；若证书报错：查 DNS 是否真已生效（P-06）。

**注意探针一律用 GET，不要用 `-I`（HEAD）**：ThinkPHP 开了 `url_route_must`，路由仅以 GET 注册（框架不给 HEAD 做映射），HEAD 请求不匹配任何路由会渲染 **500**——那是框架行为，不代表服务异常（安装向导等 nginx 层直答的路径不受此限）。

- **回滚：** 从 Caddyfile 删掉追加的段 → 再次 `validate` + `reload`。

---

## 9. 前端发布（本机：构建 → OSS → CDN）

**第一步：逐字写入两个 `.env.production`**（这两个文件受本机密钥保护策略约束，由你手工编辑，脚本只做守门校验、改错即拒绝打包）：

`view/Tigshop-Admin/.env.production`：

```dotenv
VITE_REQUEST_URL_PREFIX=/adminapi
VITE_BASE_URL=https://api.shop.everythingisnumber.cn
```

`view/Tigshop-Uniapp/.env.production`：

```dotenv
VITE_API_URL=https://api.shop.everythingisnumber.cn
VITE_API_PREFIX=/api/
```

**第二步：发布（二选一）：**

方式 A —— 一键发布（推荐，一端一条命令，构建 → 上传 → 刷新全自动）：

```bash
./scripts/deploy-admin.sh    # Admin 全流程：构建 → 上传 oss://admin-shop-yang/ → 刷新 admin 域名
./scripts/deploy-h5.sh       # H5 全流程：构建 → 上传 oss://h5-shop-yang/ → 刷新 h5 域名
```

方式 B —— 分步执行（需要对单个环节控制时；`oss-upload.sh`/`cdn-refresh.sh` 可加 `admin` 或 `h5` 参数只做一端）：

```bash
./scripts/build-admin.sh     # 守门断言 → npm ci → npm run build → 产物非空 + js 域名注入抽查
./scripts/build-h5.sh        # 守门断言 → npm ci → npm run build:h5 → 产物非空断言
./scripts/oss-upload.sh      # 前置三检 → aliyun oss cp 双 bucket（增量）→ ls 抽查 index.html
./scripts/cdn-refresh.sh     # profile everything 前置探测 → 两域名各一次 RefreshObjectCaches 目录级刷新
```

- **预期输出：** build-admin 末行给出产物目录 `view/Tigshop-Admin/admin-dist/`；build-h5 给出 `view/Tigshop-Uniapp/dist/build/h5/`；oss-upload 抽查到两个 bucket 的 `index.html` 对象；cdn-refresh 打印 2 个 `RefreshTaskId`（可在阿里云 CDN 控制台核对）。
- **前置失败指引：** 缺 Node.js 先装 Node（v26 已实测）；缺 `aliyun` CLI 或 profile `everything` 未配置 回第 1.4 节。
- **验证方法（P-09 检验，本机无痕窗口或 curl）：**

```bash
curl -s -o /dev/null -w '%{http_code}\n' https://h5.shop.everythingisnumber.cn/
curl -s -o /dev/null -w '%{http_code}\n' https://admin.shop.everythingisnumber.cn/
curl -s -o /dev/null -w '%{http_code}\n' https://h5.shop.everythingisnumber.cn/pages/index/index
```

三个都必须返回 **200**（深链返回 404 状态码 = 第 1.1 节「错误文档响应码 200」漏配，回该节修正后再跑一次 `cdn-refresh.sh`）。无痕窗口打开两个域名确认渲染正常。

- **回滚：** OSS 控制台回退历史版本，或本机 git 检出旧版本后重跑 build → oss-upload → cdn-refresh 重新上传旧产物并刷新。

### 微信小程序生产构建（build-mp-weixin.sh，产物交微信开发者工具上传）

本端**不走 OSS/CDN**（与本章其余流程的区别）：产物直接交微信开发者工具上传，服务器只提供 API。

```bash
./scripts/build-mp-weixin.sh
```

- **产物目录：** `view/Tigshop-Uniapp/dist/build/mp-weixin/`
- **脚本动作链：** 三条守门断言（API 地址 / API 前缀 / `VITE_STATIC_RESOURCE` 必须是 h5 绝对 URL）→ 清空产物目录 → `npm ci` → `npm run build:mp-weixin` → 删产物内 `static/mini` → 五道门
- **上传：** 微信开发者工具导入该目录 → 上传。AppID（`wxd4359032afcbfa04`）已内置在 `view/Tigshop-Uniapp/src/manifest.json` 的 `mp-weixin.appid`，导入时无需再手动覆盖。上传前置：小程序后台「服务器域名」白名单 + 第 10 章的公网可达校验文件
- **为什么脚本会先清空产物目录：** 微信开发者工具会回写产物目录（`project.config.json` 的 appid、`project.private.config.json`）。陈旧产物会让「产物 AppID 门」与「非法路径门」双双假通过——现存产物的 appid 就曾被工具回写成正式值。清空后产物 100% 由本次源码生成。
- **为什么脚本会删产物里的 static/mini（约 7.9MB）：** 小程序运行时所有图片/图标都走 `staticResource()`（`view/Tigshop-Uniapp/src/utils/index.ts:360-368`），它取 `VITE_STATIC_RESOURCE` 的 h5 绝对 URL 走网络分支，不读本地文件；源码对本地 `static/mini` 零引用（tabBar 兜底图标在 `static/images/`，属另一目录）；该目录只是 H5 产物上传 OSS 用的同源副本（见 `oss-upload.sh`）。不删则主包约 9MB，远超微信 2MB 上限，上传必被拒。
- **五道门的判据：** ① 产物 `app.json` 非空；② 产物内无任何含 `..` 的路径（微信以 `-80437` 拒绝上传）；③ 产物 js 抽查到 `api.shop.everythingisnumber.cn`；④ `project.config.json` 的 appid 唯一且等于 `src/manifest.json` 的 `mp-weixin.appid`；⑤ 主包与每个分包 ≤ 2MB（口径为**逐文件字节合计**，不用 `du`——本机 APFS 块对齐会把 1.39MB 的主包放大成 3372KB 致假失败）
- **典型失败：** ① 产物含 `..` → 源码文件名带 `..`（`find view/Tigshop-Uniapp/src -name '*..*'`），用 `git mv` 改名后重新构建；② 主包超 2MB → 有新的本地静态资源被打进主包，应改走 `staticResource()` 的网络地址，而不是抬高脚本里的阈值；③ AppID 门失败 → `src/manifest.json` 的 `mp-weixin.appid` 仍是上游模板示例值，改后重新构建即可；④ 域名抽查未命中 → 检查 `.env.production` 的 `VITE_API_URL`
- **幂等与回滚：** 可重复执行（每次清空产物重建，无累积副作用）；回滚走 git 检出旧版本后重新构建

---

## 10. 运维与调试（服务器，DEPLOY-04）

**统一约定：** 服务器侧 compose 维护统一用包装脚本（任意 shell 可用——zsh 不做变量分词、勿用 `CF=...; $CF` 写法；自动注入 `.env.deploy`，双 `-f` 钉死守 P-01）：

```bash
cd ~/fastshop
./scripts/server/cf.sh <compose 子命令与参数>    # 例：cf.sh ps / cf.sh logs -f php / cf.sh restart nginx
```

五类调试入口：

| 目的         | 命令                                                                                                                      | 预期                             |
| ------------ | ------------------------------------------------------------------------------------------------------------------------- | -------------------------------- |
| 容器状态     | `./scripts/server/cf.sh ps`                                                                                               | 五容器状态表                     |
| 看日志       | `./scripts/server/cf.sh logs -f nginx`（可换 php / queue / mysql / redis）                                                | 滚动日志，Ctrl-C 退出            |
| 进容器 shell | `./scripts/server/cf.sh exec php bash`                                                                                    | 进入 php 容器（`exit` 退出）     |
| 连数据库     | `./scripts/server/cf.sh exec mysql mysql -uroot -p"$DB_ROOT_PASSWORD" tigshop`（先 `set -a; source .env.deploy; set +a`） | mysql 交互提示符                 |
| 连 Redis     | `./scripts/server/cf.sh exec redis redis-cli -a "$REDIS_PASSWORD"`                                                        | redis-cli 提示符，`ping` 得 PONG |

**代码更新后的生效方式（PHP 层）：** 本机改码后一条命令即可：

```bash
./scripts/deploy-server.sh    # = push-code.sh（rsync 增量）+ 远端重启 php/queue
```

（分步等价写法：第 4 章 `push-code.sh` 增量上传 → 服务器执行 `./scripts/server/cf.sh restart php queue`。）生产 `zz-prod.ini` 的 opcache 不查时间戳，必须重启 php 容器才加载新代码；queue 的 listen 模式每任务起子进程，重启后与 php 同版。**若改动含 `docker/nginx` 配置文件（如 prod.conf），另需在服务器执行 `./scripts/server/cf.sh restart nginx`**（见第 12 章排查附录对应条目）。

**路由诊断对照探针法（Phase 1 实证模式）：** ThinkPHP 开了 `url_route_must`，**未知路由也渲染 500 而非 404**——看到一个 500 不要直接断定控制器异常。用对照探针区分：

```bash
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8080/api/common/config/base   # 已知存在路由，应 200
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8080/api/definitely/not-exist  # 已知不存在路由
```

目标路由与「不存在路由」状态码/页面形态一致 = 路由不存在（框架行为）；「已知路由」200 而目标路由 500 = 目标控制器异常，进容器看 php 日志（`./scripts/server/cf.sh logs php`）。

### 微信小程序服务器域名校验文件（MP-01 前置，公网可达）

微信开放平台「开发管理 → 开发设置 → 服务器域名」要求校验文件从 API 根目录可达：本机浏览器打开 `https://api.shop.everythingisnumber.cn/ko6TDLzsw6.txt` 应返回 200，内容为一个 32 位十六进制串（**无末尾换行**）。

**两个条件必须同时具备（缺一即 404）：**

1. **文件在 docroot**：`php/public/ko6TDLzsw6.txt`。`php/public/` 不在第 4 章 `push-code.sh` 的排除清单内，随 push-code 自动到位。**被服务的唯一副本就是这一份**——`docs/ko6TDLzsw6.txt`（微信下发件原始留存）命中排除清单里的 `--exclude='/docs/'`、永不上服务器，只在本机当作 `cmp` 比对基准。
2. **nginx 精确放行**：`docker/nginx/prod.conf` 的 `location = /ko6TDLzsw6.txt`。第 0 章的收口 `location / { return 404; }` 之下，不放行则一律 404。

**红线：只用精确匹配（`location =`），禁按后缀/正则等通配放行**——通配会把 docroot 里任意文本文件暴露到公网；「API 之外一律 404」是 D-08/D-09 的收口面，例外只能逐个点名。

**步骤 1（本机）：推送文件。** 先预演，确认清单含 `php/public/ko6TDLzsw6.txt`：

```bash
./scripts/push-code.sh --dry-run
```

确认后实跑（幂等，可重跑）：

```bash
./scripts/push-code.sh
```

**步骤 2（服务器）：校验配置并重载 nginx。**

```bash
cd ~/fastshop
./scripts/server/cf.sh exec nginx nginx -t          # 必须通过才继续
./scripts/server/cf.sh exec nginx nginx -s reload
```

**为什么必须显式重载：** nginx 配置是 bind mount（`docker-compose.prod.yml`），内容变化 compose 不感知；`10-up.sh` 的 `up -d` 对已运行容器也不会重启 nginx——少这一步，新 location 不生效，目标路径照旧 404。等价写法 `./scripts/server/cf.sh restart nginx`（本手册既有口径，二选一）；本流程推荐前者：不停容器、零中断。先 `nginx -t` 再 reload，校验失败不起新配置，站点不中断。

**步骤 3（服务器回环，先判死再上公网）：** 三条 GET 探针：

```bash
curl -s -o /dev/null -w '%{http_code} %{content_type}\n' http://127.0.0.1:8080/ko6TDLzsw6.txt   # 应 200 text/plain
curl -sS http://127.0.0.1:8080/ko6TDLzsw6.txt                                                  # 响应体目视：32 位十六进制串
curl -s -o /dev/null -w '%{http_code}\n' http://127.0.0.1:8080/robots.txt                      # 应 404——收口面未被放宽的机械证据
```

（`127.0.0.1:8080` 为服务器回环映射，见第 5 章。探针一律 GET，禁 `-I`/HEAD：ThinkPHP 不给 HEAD 映射路由、会渲染 500，见第 8 章与第 12 章对应条目。）

**步骤 4（本机公网，需第 8 章 Caddy 已上线、DNS 已生效）：**

```bash
curl -sS -o /dev/null -w '%{http_code} %{content_type}\n' https://api.shop.everythingisnumber.cn/ko6TDLzsw6.txt   # 应 200 text/plain
curl -sS https://api.shop.everythingisnumber.cn/ko6TDLzsw6.txt | cmp - php/public/ko6TDLzsw6.txt                  # 无输出即字节一致
```

**步骤 5：** 回微信开放平台点「校验」。

**更换校验文件时：** 改两处——`php/public/<新文件名>.txt` 与 `docker/nginx/prod.conf` 的 `location = /<新文件名>.txt`——再重跑步骤 1-4；随后删掉旧文件的 location 行与旧文件本身（不放行＝不留暴露面）。

**常见失败：**

| 现象                     | 原因                                                          | 处理                                                          |
| ------------------------ | ------------------------------------------------------------- | ------------------------------------------------------------- |
| 目标路径 404             | 只放了文件没加 location；或改了配置没 reload（bind mount 内容变化 compose 不感知） | 按步骤 1-2 补齐：加 `location =` 行后重新 `nginx -t` + reload |
| 200 但内容不符           | 文件带了末尾换行或非字节级复制（`echo` 会追加 `\n`）          | 重写文件（`printf '%s'`），`wc -c` 必须为 32                  |
| 公网 404 而服务器回环 200 | 第 8 章 Caddy 追加段未上线，或 DNS 未生效                     | 回第 8 章核对，并按第 2 章确认解析                            |

**回滚：** 删除 `docker/nginx/prod.conf` 的 `location = /ko6TDLzsw6.txt` 行 → `./scripts/push-code.sh` → 同步骤 2 的 `nginx -t` + reload。文件本身留在 docroot 无副作用（不放行即不可达）。

---

## 11. 回滚总表

| 步骤                  | 回滚动作                                                                                                          |
| --------------------- | ----------------------------------------------------------------------------------------------------------------- |
| 控制台准备（第 1 章） | 控制台改回/解绑即可，无破坏性                                                                                     |
| DNS（第 2 章）        | 删除记录                                                                                                          |
| preflight（第 3 章）  | 只读，无需回滚                                                                                                    |
| 代码上传（第 4 章）   | 幂等可重跑；git 检出旧版本重新推送                                                                                |
| 起栈（第 5 章）       | `./scripts/server/cf.sh down`；全新库可 `./scripts/server/cf.sh down -v` 连数据卷重来                             |
| 安装向导（第 6 章）   | 删 `php/.env` + `php/install.lock` 后重跑（全新库场景）                                                           |
| 验证（第 7 章）       | 只读，无需回滚                                                                                                    |
| Caddy（第 8 章）      | 删除追加段 → `caddy validate` → `reload`（零停机）                                                                |
| 前端发布（第 9 章）   | OSS 版本回退 或 重新上传旧产物 + `cdn-refresh.sh` 刷新                                                            |
| 数据卷                | `docker compose -f docker-compose.yml -f docker-compose.prod.yml down -v`（**数据全毁**，仅全新部署确认可弃时用） |

---

## 12. 故障排查附录

| 现象                                                                     | 判据/原因                                                                                                                                                                                     | 处理                                                                                                                                                                                               |
| ------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 浏览器报 CORS「multiple values」                                         | `curl -I https://api.shop.everythingisnumber.cn/api/common/config/base` 见**两行** `Access-Control-Allow-Origin`（P-02：上游中间件硬编码 `*`，prod.conf 的 `fastcgi_hide_header` 屏蔽未生效） | 确认服务器挂的是 `docker/nginx/prod.conf` 而非本地 `default.conf`；改后 `./scripts/server/cf.sh restart nginx`                                                                                     |
| 浏览器报请求头不被允许类 CORS 错误（ACAO 正常）                          | 预检响应 `Access-Control-Allow-Headers` 未覆盖前端自定义请求头——典型案例：登录请求带 `X-CSRF-Token`，nginx 名单漏列即被拦截（「request header field x-csrf-token is not allowed」）           | 补齐 `prod.conf` 的 Allow-Headers 名单（须为上游中间件名单超集），`push-code.sh` 后 `./scripts/server/cf.sh restart nginx`                                                                         |
| 验证码/JWT/队列全异常但无明显报错                                        | P-08：`php/.env` 的 REDIS `PASSWORD =` 行为空（向导 redispwd 未写入）                                                                                                                         | 检查该行为空 → 确认 `REDIS_PASSWORD` 已注入后重跑 `20-install.sh`（其收口校验会拦截空口令）                                                                                                        |
| 双前端域名 HTTPS 证书报错                                                | P-05：免费证书 3 个月到期                                                                                                                                                                     | 按第 1.3 节季度续期步骤换证；用到期自查命令确认 `notAfter`                                                                                                                                         |
| 安装向导 step2 可写性检测失败                                            | 宿主目录属主未交给 www-data（uid 33）                                                                                                                                                         | 重跑 `10-up.sh` 权限段，或手工 `sudo chown -R 33:33 php/runtime php/public/storage`（安装期还需 `php` 与 `php/public`，向导完成后收回）                                                            |
| `20-install.sh` 报「容器 queue 未在运行」                                | queue 安装前 crash-loop 属预期（无 `php/.env`）；早期版本脚本把 queue 误计入前置必检清单                                                                                                      | 仓库版已修复（必检清单仅 nginx/php/mysql/redis，脚本末尾自动 restart queue）；服务器旧副本可临时绕过：`sed -i 's/nginx php queue mysql redis/nginx php mysql redis/' scripts/server/20-install.sh` |
| `20-install.sh` 报 step2 未通过项含 swoole                               | swoole 是向导 step2 的提示项（`php-fpm` 模式不需要 think-swoole；Phase 1 本地安装同样未装且全流程走通），早期版本脚本把「任何 status:false」当硬失败                                          | 仓库版已修复（门禁仅对非 `swoole_ext` 的未通过项报错，swoole 打印 `[INFO]` 放行）                                                                                                                  |
| `10-up.sh` 构建卡在镜像/扩展拉取                                         | 00-preflight 的 WARN 级外网探测曾告警（Docker Hub / pecl.php.net 直连不通）                                                                                                                   | 首选在本机执行 `scripts/build-image.sh` 交叉构建并传输成品镜像（服务器零编译）；仅当确有 registry mirror/加速器时以 `FASTSHOP_FORCE_BUILD=1` 回退服务器本地构建                                    |
| compose 输出出现 3307/6380 或 zz-dev.ini                                 | P-01：裸跑了不带双 `-f` 的 compose 命令，override 混入                                                                                                                                        | 立即 `./scripts/server/cf.sh down`，此后一切命令用第 10 章的 `cf.sh` 写法                                                                                                                          |
| 深链刷新返回 404 状态码（内容正常）                                      | P-09：OSS 静态托管「错误文档响应码」未选 200                                                                                                                                                  | 回第 1.1 节补配，再跑 `cdn-refresh.sh`                                                                                                                                                             |
| 部署后 API 500，不确定路由还是代码                                       | ThinkPHP `url_route_must` 下未知路由也 500                                                                                                                                                    | 用第 10 章对照探针法区分                                                                                                                                                                           |
| 公网 `curl -sI`（HEAD）返回 500，GET 正常                                | ThinkPHP 路由仅以 GET 注册、框架不给 HEAD 做映射，`url_route_must` 下 HEAD 不匹配任何路由渲染 500                                                                                             | 属框架行为，非服务异常；探针一律用 GET（`curl -s -o /dev/null -w '%{http_code}'`），见第 8 章与验收清单                                                                                            |
| 改了 `.env.deploy` 的 DB 口令但应用连不上库                              | IN-07：MySQL 口令首初始化定型，改 env 不改库                                                                                                                                                  | 进容器 `ALTER USER` 同步，或全新库 `down -v` 后重建（第 5 章说明）                                                                                                                                 |
| `oss-upload.sh` 报 403「must be addressed using the specified endpoint」 | 请求签名账号与 bucket 所属账号不一致（跨账号形态）或地域不符——多因误用了其他项目账号的凭证（如 `~/.ossutilconfig`）                                                                           | 确认 `aliyun configure list` 中 profile `everything` 用的是**本项目账号**（`aliyun configure --profile everything` 重配）                                                                          |

---

## 13. 收尾：AccessKey 轮换（安全收口）

部署与验收全部通过后，**立即到阿里云控制台轮换本次部署使用的 AccessKey**——它曾以明文出现在对话记录中。轮换后更新 `aliyun configure --profile everything` 的凭证（本项目 OSS/CDN 统一凭证体系，见第 1.4 节），并重跑一次 `oss-upload.sh` 与 `cdn-refresh.sh` 的前置检查确认可用。

**最后一步：** 打开 `scripts/acceptance-checklist.md`，五组条目逐条勾选——全部打勾即 Phase 2 端到端验收通过。
