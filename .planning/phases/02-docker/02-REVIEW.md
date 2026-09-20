---
phase: 02-docker
reviewed: 2026-09-20T00:00:00Z
depth: standard
files_reviewed: 17
files_reviewed_list:
  - docker-compose.prod.yml
  - docker/nginx/prod.conf
  - docker/php/Dockerfile
  - docker/php/zz-prod.ini
  - scripts/acceptance-checklist.md
  - scripts/build-admin.sh
  - scripts/build-h5.sh
  - scripts/cdn-refresh.sh
  - scripts/lib/preflight.sh
  - scripts/oss-upload.sh
  - scripts/push-code.sh
  - scripts/README.md
  - scripts/server/00-preflight.sh
  - scripts/server/10-up.sh
  - scripts/server/20-install.sh
  - scripts/server/30-verify.sh
  - scripts/server/caddy-api-snippet.conf
findings:
  critical: 2
  warning: 9
  info: 7
  total: 18
status: fixed
---

# Phase 2: Code Review Report

**Reviewed:** 2026-09-20
**Depth:** standard（含跨文件实证：base compose 合并语义、`.example.env` 字节级行尾、安装向导源码、npm script 名、nginx location 匹配规则）
**Files Reviewed:** 17
**Status:** issues_found

## Summary

整体资产质量高于平均水平：P-01 双文件钉死、`:?` 口令守卫、守门断言、幂等跳过、容器内 `www-data` 显式自检等设计都是真防御而非摆设。但仍发现两个必须修复的问题：

1. **安装向导在公网暴露窗口内可被抢跑**（手册章节顺序使 `/api/install/index` 在 Caddy 公网生效后、`install.lock` 生成前对互联网完全开放，无 IP/令牌限制）。
2. **`20-install.sh` 的 P-08/D-17 两条收口断言永远无法通过**：`php/.example.env` 是纯 `\r`（CR）行尾（`od -c` 实证全文无 `\n`），向导 `file_put_contents` 原样继承，而 grep 只按 `\n` 分行——`^PASSWORD =.\+` 与 `^DEBUG = false` 两条锚点永假（已用同字节样本实测 NO-MATCH）。脚本在 step3 安装成功后必然以 `[FAIL]` 退出，且 P-08 空口令守卫形同虚设（无论口令是否为空都报同一错误，零信号）。

此外有 9 条 WARNING（凭证经 curl argv/Shell 历史泄露、JSON 未转义、DEPLOY_ROOT 未导出时 compose 静默挂 `/php`、30-verify mysql 探针未守 `set -e`、opcache 扩展未安装致 zz-prod.ini 死配置、`$USER` 依赖、脚本指引指向不存在的手册章节、`.env` 安装后 0644 全局可读）与 7 条 INFO。

已验证为安全的疑似点（不再列为发现）：nginx `add_header` 空值跳过语义（白名单外 ACAO 不签发，符合 nginx headers 模块实现）、`location = /index.php` 携参精确匹配、`^/(api|adminapi|im)(/|$)` 锚定不误吞 `/img/`、`[DB]` 段用 `PASS` 不会与 `[REDIS]` 的 `PASSWORD` 串行、`json_encode` 输出无空格 `"code":0`/`"status":false` 与脚本断言一致、compose `$$MYSQL_ROOT_PASSWORD` 转义正确、rsync `.env*` 不误伤 `.example.env`。

## Critical Issues

### CR-01: 安装向导 step3 在部署窗口内对公网无认证开放，可被抢跑接管

**File:** `scripts/README.md:16-29,127-164`、`docker/nginx/prod.conf:35`、`scripts/server/caddy-api-snippet.conf:21-23`
**Issue:** 手册钉死的顺序是「第 3 章 Caddy 公网反代生效 → 第 6 章起栈 → 第 7 章安装」。起栈完成到 step3 提交成功之间存在数分钟窗口，期间 `https://api.shop.everythingisnumber.cn/api/install/index?step=3` 对互联网完全开放：已核对 `php/public/install/index.php` 源码，`install.lock`/`.env` 存在性是唯一守卫（第 31 行），守卫之前 step1/2/3 无任何 IP 限制、令牌或会话门槛，任何客户端都可 POST step3 写入自己的管理员账号密码并完成安装（向导在容器内执行，攻击者传 `dbhost=mysql` 同样可达内网库）。prod.conf 只屏蔽了物理路径 `^~ /install`（第 20 行），API 路由形态 `/api/install/index` 不受其约束；Caddy 片段将域名直接公网反代。域名在 Caddy 签发证书瞬间即进入 Certificate Transparency 日志，对新主机名的自动化扫描是现实威胁，每次全新部署都必然产生该窗口。
**Fix:** 首选——调整章节顺序为「起栈（6）→ 安装（7）→ 验证（8）→ 最后才追加 Caddy 段并 reload（3）」，公网反代生效时 `install.lock` 已存在、向导自闭（502 期间公网根本摸不到向导，第 3 章现有的「起栈前 502 属正常」表述恰好证明此顺序可行）。备选——在 prod.conf 增加部署期临时段并在安装后移除：

```nginx
# 部署期临时：安装完成前拦截公网对向导 API 的访问（20-install.sh 走 127.0.0.1:8080 同源，
# 无法与经 Caddy 的公网流量在 remote_addr 上区分，故推荐用章节顺序根治，此段为备选）
location ^~ /api/install {
    return 404;
}
```

并在验收清单增补一条「起栈后、安装前，公网访问 `/api/install/index?step=1` 不得可达」的负向检查。

### CR-02: `.example.env` 纯 CR 行尾使 20-install.sh 两条收口 grep 断言永假，脚本必然假失败且 P-08 守卫失效

**File:** `scripts/server/20-install.sh:87-90`（根因文件 `php/.example.env`，非本次范围但为证据链）
**Issue:** `od -c php/.example.env` 实证该文件以裸 `\r`（0x0D）为行分隔符，全文无任何 `\n`。向导 step3 用 `file_get_contents` + `str_replace` + `file_put_contents` 生成 `php/.env`，行尾原样继承（已核对 `php/public/install/index.php:512-527`）。grep 只按 `\n` 分行，因此整个 `.env` 对 grep 而言是一行、行首是 `[APP]`。已用同字节样本实测：`grep -q "^PASSWORD =.\+"` → NO-MATCH，`grep -q "^DEBUG = false"` → NO-MATCH。后果：① step3 安装明明成功，脚本却在第 87 行以 `[FAIL] P-08：...口令行为空` 退出 1，把运维引向错误排查方向；② P-08 守卫（redis 空口令检测）彻底失效——口令为空也报这个错、口令正常也报这个错，检查零信号；③ 第 90 行 D-17 检查同样永远达不到。注意应用运行时不受影响（PHP ini 扫描器接受裸 `\r`，Phase 1 本地已实证向导可用），破坏仅限于本脚本的两条断言。
**Fix:** 断言前先做行尾归一化：

```bash
# ③ P-08：.env 的 REDIS 口令行非空（模板为纯 CR 行尾，先归一化再断言）
tr -d '\r' < php/.env | grep -q "^PASSWORD =.\+" || { echo "[FAIL] P-08：php/.env 的 REDIS PASSWORD 行为空——排查向导 redispwd 传参与 REDIS_PASSWORD 注入"; exit 1; }
# ④ D-17：APP_DEBUG=false
tr -d '\r' < php/.env | grep -q "^DEBUG = false" || { echo "[FAIL] php/.env 的 DEBUG 非 false（D-17 红线）——排查 .example.env 模板"; exit 1; }
```

## Warnings

### WR-01: step3 JSON body 裸插值，口令含 `"` 或 `\` 即破坏 JSON 致安装失败

**File:** `scripts/server/20-install.sh:61-75`
**Issue:** `DB_PASSWORD` / `ADMIN_PASS` / `REDIS_PASSWORD` 直接嵌入双引号字符串构造 JSON。口令若含 `"` 或 `\`（用户未按手册用 `openssl rand -base64 24` 生成时完全可能），JSON 语法被破坏；向导 `json_decode` 得 null 后按「请设置数据库地址」泛化报错（已核对向导 null 参数路径），脚本只报 `step3 请求失败`，排查方向全错。含 `","account":"x` 形态的口令还可篡改其他字段语义（JSON 注入）。
**Fix:** 用 `jq -n` 构造（服务器 preflight 未保证 jq，可在 `require_cmd` 补检），或落临时文件：

```bash
payload=$(mktemp); chmod 600 "$payload"
jq -n --arg dbpwd "$DB_PASSWORD" --arg acct "$ADMIN_USER" --arg apass "$ADMIN_PASS" --arg rpwd "$REDIS_PASSWORD" \
  '{dbname:"tigshop",dbhost:"mysql",dbport:"3306",dbuser:"tigshop",dbpwd:$dbpwd,account:$acct,password:$apass,redishost:"redis",redisport:6379,redispwd:$rpwd,redisselect:1}' > "$payload"
step3_out=$(curl -sf --max-time 300 -X POST "$BASE/api/install/index?step=3" -H 'Content-Type: application/json' -d @"$payload") || { rm -f "$payload"; echo "[FAIL] step3 请求失败——执行 \$CF logs php 排查"; exit 1; }
rm -f "$payload"
```

### WR-02: 三个口令经 curl argv 明文出现在服务器进程表，最长暴露 300 秒

**File:** `scripts/server/20-install.sh:61-75`
**Issue:** `curl -d "{...口令...}"` 使整个 JSON body（含 DB 口令、Redis 口令、后台管理员初始口令）成为 curl 进程的命令行参数，服务器上任何本地用户 `ps`/`/proc/<pid>/cmdline` 可读；step3 `--max-time 300`（pure.sql 导入），暴露窗口长。与仓库自立的「密钥不落文件/不落命令行」红线（D-15/D-16 在 oss/cdn 脚本中严格执行）形成自相矛盾。
**Fix:** 同 WR-01 的 `-d @"$payload"`（mktemp + chmod 600）或 stdin（`curl -d @-`），口令不进 argv。

### WR-03: 手册第 7 章 `ADMIN_PASS='...' ./scripts/...` 内联赋值会把管理员口令写进 shell 历史文件

**File:** `scripts/README.md:264`
**Issue:** 交互式 bash 中 `ADMIN_PASS='<请自行生成>' ./scripts/server/20-install.sh` 整行进入 `~/.bash_history`——口令落了文件，恰好违反手册首屏「任何密钥、AccessKey、数据库口令都不得写入本仓库的任何文件」之外的隐含红线（第 6 章 `.env.deploy` 用 heredoc 就没有这个问题，heredoc 内容不进历史）。
**Fix:** 手册改为：

```bash
read -s -p "后台管理员初始密码: " ADMIN_PASS && export ADMIN_PASS && echo
./scripts/server/20-install.sh
```

并在验收后提示 `unset ADMIN_PASS`。

### WR-04: `DEPLOY_ROOT` 未导出且无 `:?` 守卫，缺失时 compose 静默把 `/php` 挂进容器

**File:** `docker-compose.prod.yml:14,20,26`、`scripts/server/10-up.sh:11`
**Issue:** 三个服务的 bind mount 源均为 `${DEPLOY_ROOT}/php`，但：① prod.yml 对 `DEPLOY_ROOT` 没有像口令那样用 `${DEPLOY_ROOT:?...}`；② `10-up.sh:11` 的兜底 `DEPLOY_ROOT="${DEPLOY_ROOT:-$HOME/fastshop}"` 不导出（非导出的 shell 变量不进子进程环境；compose 也不会自动读 `.env.deploy`，项目目录又无 `.env`）。若用户的 `.env.deploy` 漏写 `DEPLOY_ROOT`（手册模板含它，但模板是手抄的），`$CF up` 收到的 `DEPLOY_ROOT` 为空串，compose 只打一条易淹没在构建输出里的 warning，随后把宿主机 `/php`（不存在则造空目录）挂进 nginx/php/queue——五容器照常 "running"、预检照样通过，但 API 全灭，与成功部署难以区分。
**Fix:** prod.yml 三处改为 `${DEPLOY_ROOT:?必须设置 DEPLOY_ROOT}`（与口令同待遇），且 10-up.sh 兜底行加 `export DEPLOY_ROOT`。

### WR-05: 30-verify.sh mysql 探针的命令替换未守 `set -euo pipefail`，口令错误时脚本静默猝死

**File:** `scripts/server/30-verify.sh:67`
**Issue:** `tables=$($CF exec -T mysql mysql ... 2>/dev/null | wc -l | tr -d ' ')` 是全文唯一未加 `|| true`/`|| echo` 兜底的命令替换赋值（同文件第 37、45 行都有）。pipefail 下 mysql 认证失败（口令错/容器异常）→ 管道非零 → 赋值语句非零 → `set -e` 直接终止脚本，第 71 行设计好的 `[FAIL] mysql 表计数 ...` 诊断分支永远到不了，运维拿不到任何输出来定位。
**Fix:** 行尾补 `|| true`（与同文件既有写法对齐）：

```bash
tables=$($CF exec -T mysql mysql -N -utigshop -p"$DB_PASSWORD" tigshop -e "SHOW TABLES;" 2>/dev/null | wc -l | tr -d ' ' || true)
```

### WR-06: Dockerfile 未安装 opcache 扩展，zz-prod.ini 的 opcache.* 全部为死配置

**File:** `docker/php/Dockerfile:10`、`docker/php/zz-prod.ini:4-6`
**Issue:** 官方 `php:8.3-fpm` 镜像默认不含 Zend OPcache，必须 `docker-php-ext-install opcache`。Dockerfile 只装了 `bcmath gd mysqli pdo_mysql zip` + pecl redis（已 grep 实证全文 0 处 opcache）。后果：zz-prod.ini 的三条 opcache 指令被 PHP 静默忽略；生产无任何 opcode 缓存，与配置意图相反；且 README 第 10 章「opcache 不查时间戳，必须重启 php 容器才加载新代码」的运维约定建立在一个不存在的组件上（重启仍有 File 缓存层面的意义，但文档理由是错的）。zz-dev.ini 同样两条 opcache 指令（Phase 1 遗留同源问题）。
**Fix:** Dockerfile 第 10 行扩展清单加 `opcache`：

```dockerfile
&& docker-php-ext-install -j$(nproc) bcmath gd mysqli pdo_mysql zip opcache \
```

### WR-07: 20-install.sh 权限收回依赖 `$USER`，非登录 shell 下 `set -u` 猝死且留下 www-data 属主

**File:** `scripts/server/20-install.sh:81`
**Issue:** `sudo chown "$USER:$USER" php php/public` 在 step3 成功之后执行。cron、部分 `ssh user@host 'cmd'` 非登录上下文中 `$USER` 可能未设置，`set -u` 直接致命退出——安装已完成但属主未收回（`php/` 留在 33:33）、install.lock 补锁与两条收口断言全部跳过，现场状态与报错完全不匹配。
**Fix:** `sudo chown "$(id -un):$(id -gn)" php php/public`

### WR-08: 30-verify.sh 成功末行指引指向不存在的手册章节且顺序错误

**File:** `scripts/server/30-verify.sh:85`
**Issue:** 输出「可继续手册『Caddy 反代与 HTTPS』章节」——手册无此章节名（第 3 章叫「Caddy 追加 api 反代段（服务器，HTTPS 签发）」），且按手册钉死的顺序 Caddy 是第 3 章、在验证（第 8 章）之前早已完成；验证后的下一步实为第 9 章「前端发布」。部署尾声给运维一个不存在且已过时的指引，属 doc-command 准确性缺陷。
**Fix:** 改为 `echo "七项验证全部 PASS——后端链路就绪，可继续手册第 9 章「前端发布」"`。

### WR-09: 安装生成的 `php/.env` 为 0644 全局可读，收口段未收紧

**File:** `scripts/server/20-install.sh:79-91`
**Issue:** 向导写 `.env` 前的 `@chmod(APP_DIR.'/.env', 0777)` 作用在尚不存在的文件上必然失败（`@` 吞掉），`file_put_contents` 以 php-fpm 默认 umask 022 落盘为 0644（已核对 `php/public/install/index.php:525-530`）。`.env` 内含 DB 双口令、Redis 口令、JWT SECRET，服务器上任意本地用户可读。收口段做了 chown/补锁/断言，唯独没有收紧权限。
**Fix:** 收口段补一行：`chmod 600 php/.env`（属主 www-data 保持不变，php-fpm 仍可读）。

## Info

### IN-01: build-h5.sh 缺产物 js 域名注入抽查，与 build-admin.sh 不对称

**File:** `scripts/build-h5.sh:38-42`（对照 `scripts/build-admin.sh:42-45`）
**Issue:** Admin 构建会 `grep -rq 'api\.shop\.everythingisnumber\.cn' admin-dist` 验证 API 地址真的进了产物；H5 只断言 index.html 非空。vite 变量名若被改错（守门断言只查 `.env.production` 文本、不查 vite 配置实际消费的变量名），H5 可带着错误 API 地址通过全部闸门。
**Fix:** 补一条对 `view/Tigshop-Uniapp/dist/build/h5` 的同模式 grep 抽查。

### IN-02: 00-preflight docker 主版本检查在非数字解析时「失败方向」反了

**File:** `scripts/server/00-preflight.sh:20-25`
**Issue:** `[ "$docker_major" -lt 20 ] 2>/dev/null` 在 `docker_major` 为非数字时 test 报错（退出 2），`||` 链整体为假 → 落入 else 分支打 `say_ok "docker 版本 X ≥ 20"`——解析失败被报成通过。同文件磁盘检查（第 38 行）的写法是 fail-safe 的，两处不一致。
**Fix:** 数字校验先行：`[[ "$docker_major" =~ ^[0-9]+$ ]] && [ "$docker_major" -ge 20 ]`，否则 say_fail。

### IN-03: 00-preflight 端口检查硬编码 8080，与全链 `HTTP_PORT` 可配置不一致

**File:** `scripts/server/00-preflight.sh:45-53`
**Issue:** compose/20-install/30-verify 都吃 `${HTTP_PORT:-8080}`，唯独 preflight 写死 `:8080`。改端口部署时 preflight 检的是错误端口（漏报真实冲突/误报 8080 占用）。
**Fix:** 检查 `${HTTP_PORT:-8080}`，与 20/30 两脚本口径一致。

### IN-04: `confirm_danger()` 无任何调用方

**File:** `scripts/lib/preflight.sh:28-36`
**Issue:** 公共库中定义的危险操作确认函数在全部 17 个被审资产中无人 source 后调用（`down -v` 等高危动作在手册里均为人肉执行）。当前属死代码。
**Fix:** 保留则注明预留用途；或删除，待首个危险脚本落地时再引入。

### IN-05: Dockerfile 头注释自称「本地开发镜像」，实为生产构建同一镜像

**File:** `docker/php/Dockerfile:1`
**Issue:** 头注释写「FastShop 本地开发 PHP-FPM 镜像（Phase 1 新增资产）」，但 base compose 的 `build: ./docker/php` 被 `10-up.sh` 在服务器上原样构建——它就是生产镜像。注释误导后续维护者以为生产另有镜像。
**Fix:** 注释改为「本地/生产共用 PHP-FPM 镜像」。

### IN-06: 10-up.sh 的 P-01 预检对渲染后全文 grep `3307|6380`，口令碰巧含该子串会误伤

**File:** `scripts/server/10-up.sh:23`
**Issue:** `openssl rand -base64 24` 产物可含数字子串 `3307`/`6380`；若口令出现在 `config` 输出的 environment 段，预检误报「override 混入」并拒绝起栈，方向误导。概率低但排查痛苦。
**Fix:** 收窄匹配面，如 `$CF config | grep -E 'published:.*"(3307|6380)"|zz-dev\.ini'`（只盯 ports 发布段与 dev ini 挂载）。

### IN-07: 手册未提示 mysql 口令为「首初始化生效」，改 `.env.deploy` 不会改库口令

**File:** `scripts/README.md:223-239`
**Issue:** `MYSQL_ROOT_PASSWORD`/`MYSQL_PASSWORD` 只在 mysql 数据卷首次初始化时生效；运维后续轮换 `.env.deploy` 口令后 `10-up.sh` 照过、容器照跑，但应用/探针用新口令连库全部 1045。第 12 章故障表未收录该形态。
**Fix:** 第 6 章口令模板处加一句「mysql 口令首初始化后固化在数据卷；后续修改须 `down -v` 重建或手工 ALTER USER」，并在故障表补一行「API/探针全 1045 且近期改过 .env.deploy 口令」。

---

_Reviewed: 2026-09-20_
_Reviewer: Claude (gsd-code-reviewer)_
_Depth: standard_

---

## 处置记录（2026-09-20，用户决策「全修（含 CR-01 重排）」后由编排器内联修复）

| 条目 | 处置 | 修复提交 | 验证 |
|------|------|----------|------|
| CR-01 | **已修复（章节重排）**：手册顺序改为 DNS→preflight→push-code→up→install→verify→**Caddy（最后）**→前端；install.lock 生成前安装向导仅在回环可达 | `00c77d51` | README 章序断言：Caddy 第 8 章在安装 6/验证 7 之后 |
| CR-02 | **已修复**：20-install.sh 收口断言先 `tr '\r' '\n'` 归一化（真实 .example.env 纯 CR 样本实测命中；空口令仍正确拒判） | `e622b360` | 本地 CR-only/CRLF/空口令三样本实测 |
| WR-01 | **已修复**：口令含 `"`/`\` 守门拒跑（指引 base64 生成） | `e622b360` | 守门实测拦截 |
| WR-02 | **已修复**：step3 JSON 改 600 权限临时文件 `-d@` 传递，用后即删，口令不进 argv | `e622b360` | JSON 合法性与 600 权限实测 |
| WR-03 | **已修复**：ADMIN_USER/ADMIN_PASS 改入 .env.deploy（600），不再命令行内联 | `00c77d51` | 手册第 5/6 章 |
| WR-04 | **已修复**：10-up/20-install/30-verify 均 `export DEPLOY_ROOT` 兜底 | `e622b360` | bash -n + 语义审查 |
| WR-05 | **已修复**：mysql 表计数管道补 `\|\| true`，口令错误落入 FAIL 分支 | `e622b360` | bash -n |
| WR-06 | **误报排除**：本机 fastshop-php 镜像实测 `Zend OPcache` 已加载（`extension_loaded("Zend OPcache")=yes`），与 01-REVIEW 裁决一致；Dockerfile 维持不装 | — | `docker run fastshop-php php -m` 实测 |
| WR-07 | **已修复**：chown 收回改 `id -un`/`id -gn` | `e622b360` | bash -n |
| WR-08 | **已修复**：30-verify 末行指引对齐新章序（Caddy 第 8 章） | `e622b360` | 与 README 章题逐字一致 |
| WR-09 | **已修复**：收口补 `sudo chmod 600 php/.env` | `e622b360` | bash -n |
| IN-01 | **已修复**：build-h5.sh 补 js 域名注入抽查（对称 build-admin） | `32577d17` | bash -n |
| IN-02 | **复核不成立，保持现状**：非数字解析走 fail-closed 拒绝（`[ -z ] \|\| [ -lt ]` 任一为真即 FAIL），方向正确 | — | 逐路径推演 |
| IN-03 | **已修复**：00-preflight 端口检查参数化 `${HTTP_PORT:-8080}` | `99b3c2de` | awk -v 实测（8080 检出、18080 不误判） |
| IN-04 | **保留**：`confirm_danger()` 是 D-00 质量要求的库级 API（lib/preflight.sh），供未来危险操作复用，非死代码 | — | — |
| IN-05 | **已修复**：Dockerfile 头注释更正为本地/生产共用 | `99b3c2de` | — |
| IN-06 | **已修复**：P-01 预检端口模式收紧为 `"3307"`/`:3307:3306` 等映射形态，base64 口令数字子串不误伤 | `99b3c2de` | 双样本实测（检出 override、不伤口令） |
| IN-07 | **已修复**：手册起栈章 + 排查附录补「MySQL 口令首初始化生效」说明 | `43a94a3b` | 关键词断言 |

**残留风险：** 无未处置的 Critical/Warning。手册执行顺序已偏离 02-03-PLAN.md must_have 首条字面（用户批准的 CR-01 重排，详见 02-03-SUMMARY.md Deviations）。
