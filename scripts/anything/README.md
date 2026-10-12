# anything 实例部署手册（scripts/anything/ 执行入口）

> 本手册是 **anything 实例**（同一仓库里的第二个独立商城）部署的唯一入口：所有服务器端操作均由**用户手工执行**，Claude 不直连生产。
> 每个章节 = 命令 + 预期输出 + 验证方法 + 回滚。命令/路径/键名照抄即可；口令示例一律以 `<请自行生成>` 占位，**任何密钥、AccessKey、数据库口令都不得写入本仓库的任何文件**。
>
> 另一个实例（fastshop）的手册是 `scripts/README.md`，两者平行、互不引用对方的配置。本套件的值只落在三处：
> `scripts/anything/config.env`（本机，被 gitignore）、服务器部署目录下的 `.env.deploy`（由使用者创建）、以及本手册的示例。

## anything 与 fastshop 的差异表（开工前先读）

| 维度 | fastshop（既有实例） | anything（本手册） |
| ---- | -------------------- | ------------------ |
| 服务器 | 既有 ECS（Alibaba Cloud Linux 3） | **另一台** ECS（Ubuntu 26.04、Docker 29.9、Compose v5.6、7G 内存 / 40G 磁盘、80/443 空闲、0 容器） |
| 域名 | 镜像结构，主域 `shop.<父域>` | 同构镜像结构，主域 `anything.<父域>`（`api.` A 记录 → 服务器；`h5.`/`admin.` CNAME → CDN） |
| OSS bucket | 两个既有 bucket | **两个新 bucket**（`H5_BUCKET` / `ADMIN_BUCKET` 两个配置键；控制台新建） |
| compose project 名 | `docker-compose.prod.yml` 的 `name: fastshop` 隐含 | 由 `-p $INSTANCE` 显式钉死（`INSTANCE=anything`）——**这是本套件与 fastshop 最实质的机制差异** |
| 部署目录 | `~/fastshop` | `~/anything`（`DEPLOY_ROOT`） |
| 镜像 tag | `fastshop-php:*` | `anything-php:*`（`PHP_IMAGE`；compose 的缺省回退值指向 fastshop 的 tag，故必须显式给） |
| Caddy 形态 | **追加**进既有 Caddyfile 末尾 | **drop-in 目录**下的独立文件（`Caddyfile.d/`，不追加、不改既有文件） |
| 配置文件 | 仓库根 `.env.local`（本机）+ 服务器 `.env.deploy` | `scripts/anything/config.env`（本机）+ 服务器 `.env.deploy`；**本套件永不读仓库根 `.env.local`** |
| 脚本目录 | `scripts/` + `scripts/server/` | `scripts/anything/` + `scripts/anything/server/`（平行套件，不动 fastshop 一个字节） |
| DNS 判据 | 手册用 `dig +short` | **DoH + 通配基线对比**（本机 `dig` 四种做法全部被劫持，详见第 2 章） |
| 前端构建 | 逐字写 `.env.production`（该实例自己的文件） | 生成 `.env.production.local` 覆盖本次构建（**不碰两个既有 `.env.production`**，它们属另一实例） |

**三条 anything 特有的新风险（各自有处置，见对应章节）：**

1. **共享 `docker/nginx/prod.conf` 的 CORS 阻断** —— 仓库里那份的 CORS 白名单是 fastshop 的两个前端域名，白名单外回空串；anything 的服务器挂它就是前端全站跨域被拦（症状像「后端坏了」）。处置：模板化 + 渲染后推送 + 渲染标记门（第 4 / 7 章）。
2. **通配 DNS 记录** —— 父域的 `*` A 记录指向 fastshop 那台服务器：anything 的域名「能解析」毫无意义，Caddy 抢在记录生效前上线会被通配解析夺走校验并持续失败直到速率限制。处置：判据改为「等于服务器 IP 且不等于通配基线」（第 2 / 8 章）。
3. **两实例共用产物目录** —— `view/Tigshop-Admin/admin-dist/` 与 `view/Tigshop-Uniapp/dist/build/h5/` 是同一份（路径由前端工程决定，改不动）：构建与上传不配对就会互相污染。处置：上传前新鲜度门 + 一键发布脚本强制配对（第 9 章）。

## 0. 首屏警告与全链路总览

**最高危陷阱（P-01，先读再动手）：** 在服务器上，一切 compose 命令**必须显式钉死三件套**——`-p $INSTANCE` 加双 `-f`：

```bash
docker compose -p "$INSTANCE" -f docker-compose.yml -f docker-compose.prod.yml <子命令>
```

两个理由缺一不可：

- `docker-compose.override.yml` 是本地开发配置（宿主端口 3307/6380、`./php` 相对路径 bind mount、zz-dev.ini），它随 rsync 一起被传上服务器；任何**不带 `-f`** 的 `docker compose up/down/logs` 都会按默认文件发现规则自动合并它，把本地开发形态静默套用到生产。双 `-f` 关闭这个自动发现。
- `docker-compose.prod.yml` 顶层写着 `name: <另一实例名>`：**不带 `-p`** 时 project 名就是那个名字，容器名、网络名（`<另一实例名>_default`）与数据卷名（`<另一实例名>_mysql-data`）全部落到另一实例名下——同机重名会互相接管。`-p $INSTANCE` 覆盖它（本机 Compose v5.1.4 实测；目标机 v5.6.0 由第 3 章 preflight 与本套件起栈脚本的同一条断言在首跑证明，不做猜测）。

**服务器上永不裸跑 `docker compose`。** 服务器侧一切 compose 操作用包装脚本：

```bash
cd ~/anything
./scripts/anything/server/cf.sh <compose 子命令与参数>    # cf.sh 自动注入 -p $INSTANCE 与 .env.deploy
```

**全链路顺序图（章节顺序即执行顺序，不可跳步）：**

```text
一次性控制台准备（OSS/CDN/证书/备案确认，第 1 章）
  → DNS 配置（第 2 章；仅第 8 章 Caddy 依赖其生效，第 3–7 章服务器作业不等它）
  → 服务器 00-preflight 探测（第 3 章）
  → 本机 push-code 代码上传 + nginx 片段渲染（第 4 章）
  → 本机 build-image.sh 镜像准备 + 服务器 .env.deploy + 10-up 起栈（第 5 章）
  → 20-install 安装向导初始化数据库（第 6 章）
  → 30-verify 八项验证（第 7 章）
  → Caddy drop-in 片段上线——公网开放（第 8 章，最后才做）
  → 前端构建/OSS 上传/CDN 刷新（第 9 章）
  → 运维与回滚（第 10–13 章）
```

**为什么 Caddy 公网上线排在最后（安全顺序，CR-01）：** 安装向导在 `php/install.lock` 生成前对任何可达者开放。若先开公网反代再安装，「起栈完成 → 安装完成」之间 `/api/install/index?step=3` 对互联网无认证可达（nginx 的 `^~ /install` 只挡物理路径、挡不住 API 路由形态），且域名随证书签发进入证书透明度日志即可被扫描器发现。把 Caddy 上线放到安装锁定之后，公网开放的那一刻系统已是成品形态——**安装向导从头到尾只曾在服务器回环上可达**。

**执行位置约定：**「本机 Mac」= 你的开发机（构建前端、rsync 推代码、OSS/CDN 工具链）；「服务器」= anything 那台 ECS。每章标题注明执行位置；本手册所有 `./scripts/anything/...` 路径在**本机**指仓库内路径，在**服务器**指 `~/anything/scripts/anything/...`（同一条 rsync 链路带上去）。

**脚本与文件总表（22 项 = 16 个 `.sh` + 6 个非 `.sh`）：**

| 文件 | 执行位置 | 用途 |
| ---- | -------- | ---- |
| `scripts/anything/config.env.example` | 本机 | 配置模板（22 个实例专有键；服务器标识三项留空） |
| `scripts/anything/config.env` | 本机 | 本机工作副本（**被 gitignore，不入库**；不含任何口令） |
| `scripts/anything/.gitignore` | — | 覆盖 `config.env` 与 `out/`（根忽略规则覆盖不到本目录这两个名字） |
| `scripts/anything/lib/anything.sh` | 被引用 | 公共库：`load_config`（含实例护栏）/ `require_var` / `require_cmd` / `confirm_danger` / `build_cf` / `CF` 别名 |
| `scripts/anything/build-admin.sh` | 本机 | Admin 生产构建（生成 `.env.production.local` → 守门 → 构建 → 产物断言 → trap 清理） |
| `scripts/anything/build-h5.sh` | 本机 | H5 生产构建（同上，另加 `VITE_STATIC_RESOURCE` 守门） |
| `scripts/anything/push-code.sh` | 本机 | 渲染 nginx 片段 → rsync 增量直传 → 渲染结果单独推送 |
| `scripts/anything/build-image.sh` | 本机 | PHP 成品镜像交叉构建（linux/amd64）+ SSH 流传输（服务器零编译） |
| `scripts/anything/deploy-server.sh` | 本机 | 服务器端代码一键更新：rsync 推送 + 远端重启 php/queue |
| `scripts/anything/oss-upload.sh` | 本机 | aliyun oss 增量同步产物到本实例两个 bucket（含产物新鲜度门） |
| `scripts/anything/cdn-refresh.sh` | 本机 | aliyun CLI 刷新本实例两个 CDN 加速域名（目录级） |
| `scripts/anything/deploy-admin.sh` | 本机 | Admin 一键发布：构建 → OSS 上传 → CDN 刷新（三段强制配对） |
| `scripts/anything/deploy-h5.sh` | 本机 | H5 一键发布：构建 → OSS 上传 → CDN 刷新（三段强制配对） |
| `scripts/anything/dns-check.sh` | 本机 | DNS 判据检查：DoH 查询 + 通配基线对比 + `curl --resolve` 服务层探针提示 |
| `scripts/anything/templates/nginx-prod.conf.tmpl` | 被引用 | prod.conf 模板（与冻结版逐字节相同，仅两行 CORS 白名单换成占位符） |
| `scripts/anything/server/00-preflight.sh` | 服务器 | 部署前环境只读探测（FAIL 级八项，含错误机器反查与 project 名断言） |
| `scripts/anything/server/cf.sh` | 服务器 | compose 包装：`-p $INSTANCE` + 双 `-f` 钉死 + 自动注入 `.env.deploy` |
| `scripts/anything/server/10-up.sh` | 服务器 | 起栈五容器（project 名硬门 + override 预检 + 镜像门 + 权限段） |
| `scripts/anything/server/20-install.sh` | 服务器 | curl 驱动安装向导 step1→2→3 + 锁定收口 |
| `scripts/anything/server/30-verify.sh` | 服务器 | 八项只读探针验证（七项 + 渲染标记门） |
| `scripts/anything/server/caddy-anything.caddyfile` | 服务器 | Caddy drop-in 片段（`Caddyfile.d/` 下的独立文件；站点块为占位符） |
| `scripts/anything/README.md` | — | 本手册 |

---

## 1. 一次性控制台准备（阿里云控制台，本机浏览器操作）

全部做完再进第 2 章。

### 1.0 前置确认项：主域备案的「新增接入」

**这是硬前置，未确认前不要上线。** 主域已备案，但**换服务器**通常需要在阿里云备案系统为**新服务器的 IP** 做一次「新增接入」（备案信息绑定的接入商/服务器 IP 变了）。请先在阿里云备案控制台确认：

- 若提示需要新增接入 → 按控制台指引提交（通常数个工作日）；完成后才能进第 2 章。
- 若确认无需（例如两台的接入商相同且接入信息未变）→ 记下确认结论与日期，继续。

> 未备案或接入未生效的域名在 CDN 侧会被拒绝解析（加速域名需满足备案要求），且国内云服务器的 80/443 会被要求整改。

### 1.1 OSS 两个 bucket 开启静态网站托管（P-09，四项一次做对）

对 `H5_BUCKET` 与 `ADMIN_BUCKET` 两个 bucket **各做一次**（OSS 控制台 → bucket → 数据管理 → 静态页面）：

1. **默认首页** = `index.html`
2. **默认 404 页** = `index.html`（让所有路由都回到应用入口，SPA history 路由依赖此项）
3. **错误文档响应码** = `200`（最容易漏的一项。漏选时：深链刷新内容能渲染、但返回的是 **404 状态码**——CDN 缓存策略、监控告警、SEO/分享抓取全部被判为死链）
4. **子目录首页** = 不开通

- **验证方法：** 配置后留到第 9 章末统一实测（深链 `curl` 应返回 200 且内容为 index.html）；此处以控制台四项逐项回看为准。
- **回滚：** 控制台随时可改回，无破坏性。

### 1.2 bucket ACL / CDN 回源鉴权核对

两个 bucket 二选一：ACL 设为**公共读**（静态站标准做法），或保持私有但在 CDN 侧开启 **OSS 回源鉴权**。不确定就先按公共读配置；后续第 9 章若出现回源 403/404，回本项检查。

### 1.3 CDN 两个加速域名 + 免费证书（P-05）

CDN 控制台创建两个加速域名：

| 加速域名 | 源站类型 | 源站 |
| -------- | -------- | ---- |
| `h5` 域名（本机 `config.env` 的 `H5_DOMAIN` 值） | **OSS 域名** | `H5_BUCKET` 的 OSS 域名 |
| `admin` 域名（本机 `config.env` 的 `ADMIN_DOMAIN` 值） | **OSS 域名** | `ADMIN_BUCKET` 的 OSS 域名 |

- 源站类型务必选「OSS 域名」（控制台默认会正确带出回源 Host；手工改过回源 Host 导致 404/403 时回查此处）。
- 加速区域选中国大陆（主域已备案，满足 CDN 备案要求）。
- 各挂一张**免费证书（个人测试证书）**：有效期**仅 3 个月**、每自然年限 20 张、**不支持自动续签**。2 域名 × 4 次/年 = 8 张，在配额内零成本。
- **季度续期步骤（每 3 个月做一次）：** 证书控制台重新申请两张免费证书 → 审核签发后到 CDN 域名管理 → 证书配置 → 替换为新证书。
- **到期自查命令（本机执行，把域名换成 `H5_DOMAIN` / `ADMIN_DOMAIN` 的值）：**

```bash
echo | openssl s_client -servername <H5_DOMAIN 值> -connect <H5_DOMAIN 值>:443 2>/dev/null | openssl x509 -noout -dates
```

（`notAfter` 即到期日。）

- **验证方法：** CDN 域名列表状态为「运行中」；证书配置显示已挂载。
- **回滚：** 域名可停用/删除，证书可解绑，均无破坏性。

### 1.4 aliyun CLI 凭证（复用既有 profile）

本套件 OSS 上传与 CDN 刷新**统一使用 aliyun CLI 的 profile**（本机 `config.env` 的 `ALIYUN_PROFILE` 键）——单一工具、单一账号体系；命令行只出现 profile 名，密钥由 CLI 配置体系管理。

- **确认**：`aliyun configure list` 里该 profile 为 **Valid**（region 与 `ALIYUN_REGION` 键一致）。
- **缺少时配置**：`aliyun configure --profile <ALIYUN_PROFILE 值>`，填入本项目账号的 AccessKey ID / Secret。

**安全提醒：** 部署用 AccessKey 若曾以明文出现在对话或终端历史中，**部署全部完成后**请到阿里云控制台轮换（见第 13 章）。

---

## 2. DNS 配置（你的 DNS 控制台）

| 记录 | 类型 | 值 |
| ---- | ---- | -- |
| `API_DOMAIN`（api 前缀） | A | **服务器公网 IP**（本机 `config.env` 的 `SERVER_PUBLIC_IP`） |
| `H5_DOMAIN`（h5 前缀） | CNAME | 阿里云 CDN 为该加速域名分配的 CNAME 值 |
| `ADMIN_DOMAIN`（admin 前缀） | CNAME | 阿里云 CDN 为该加速域名分配的 CNAME 值 |

- **本章之后即可并行推进：** 第 3–7 章全部是服务器侧/本机侧作业，**不依赖 DNS 生效**——配好记录后不必等待，直接进第 3 章，DNS 传播时间与服务器作业天然重叠。只有第 8 章（Caddy）和第 9 章（前端实测）需要 DNS 已生效。

### 判据：为什么不能用 `dig`，必须用 `dns-check.sh`

**本机（macOS + 代理/伪 IP 环境）的 UDP/53 查询被代理劫持，四类常见做法全部失效（规划期实测）：**

| 做法 | 实测结果 |
| ---- | -------- |
| `dig +short <域名>` | 对**根本不存在的域名**也返回地址 |
| `dig @<公共上游 A> <域名>` | 同上（显式指定上游也无效） |
| `dig @<公共上游 B> <域名>` | 同上（换另一家公共上游，结果相同） |
| `dig +trace <域名>` | 连根服务器的应答都来自本机代理地址 |

**自检现象：** 查一个你随手编的、必然不存在的子域名也会拿到地址——那说明你的解析器在替你作答。

**本环境下可信的两个判据：**

1. **DoH**（`https://dns.alidns.com/resolve`，走 HTTPS，不被 53/UDP 劫持）——`dns-check.sh` 用它。
2. **`curl --resolve`**（把域名直接钉到 IP，完全绕开解析）——用于区分「记录没生效」与「服务器没起来」。

**本实例还多一层陷阱：父域的 `*` 通配 A 记录指向的是 fastshop 那台服务器。** 因此 [P-06 加强版] 「域名能解析」**不是**生效证据：通配解析会替你作答。唯一判据是 **「解析结果等于 `SERVER_PUBLIC_IP` 且不等于通配基线」**。

**验证方法（本机执行，进第 8 章前必须通过）：**

```bash
./scripts/anything/dns-check.sh
```

- 脚本先用一个随机的不存在子域名取出「通配基线」，再逐域名判定（api 必须等于 `SERVER_PUBLIC_IP`；h5/admin 不得为 NXDOMAIN 且不得等于通配基线）。
- 退出码 0 且末行 `[ OK ]` 才算通过。
- **服务层探针**（脚本末尾会打印组装好的命令）：`curl --resolve` 把 api 域名钉到 `SERVER_PUBLIC_IP`——返回 200 说明服务器与证书都好、问题在 DNS 记录；连接失败或证书错说明服务器侧未就绪，回第 5–7 章。

**A 记录未生效前不要执行第 8 章**——Caddy 加了域名段但解析不到服务器，会被通配解析夺走校验并持续失败重试（Let's Encrypt 速率限制风险）。

- **回滚：** 删除记录即可。

---

## 3. 服务器环境 preflight（服务器）

SSH 登录服务器后执行只读探测（不改任何系统状态，可任意重跑）。**首次部署时部署目录里还没有脚本**——把仓库里的 `scripts/anything/`（至少 `scripts/anything/lib/anything.sh` 与 `scripts/anything/server/*.sh`）先用任意方式放上去（如 `scp`），或直接照脚本输出项逐条人工核对：

```bash
cd ~/anything 2>/dev/null || mkdir -p ~/anything && cd ~/anything
./scripts/anything/server/00-preflight.sh
```

**FAIL 级八项逐条解释：**

| # | 判据 | 不过怎么办 |
| - | ---- | ---------- |
| ① | docker 存在且 server 版本 ≥ 20（只打印实测版本，不断言主版本） | 装/起 Docker |
| ② | `docker compose version --short` 非空（**只打印实测版本**——目标机是 v5.6.0，断言 v2 会假失败） | 装 compose 插件 |
| ③ | 部署目录所在分区可用磁盘 ≥ 10G | 清理磁盘 |
| ④ | `HTTP_PORT` 空闲，或已被 `${INSTANCE}-nginx` 容器占用（重跑幂等通过） | 换端口或停占用进程 |
| ⑤ | rsync 存在 | `sudo apt-get install -y rsync`（**Ubuntu 口径**） |
| ⑥ | Caddy 运行中 + drop-in 形态探测 | 起 Caddy；探测输出**记下来给第 8 章** |
| ⑦ | **错误机器反查**：本机无另一实例前缀的容器（`name=fastshop-*`） | 命中了说明你很可能 SSH 到了 fastshop 那台——**停手核对目标机** |
| ⑧ | **project 名断言**：两个 compose 文件都在时，`config` 解析出的 project 名必须等于 `$INSTANCE`，且无 override 痕迹 | 见第 12 章「project 名不对」一条；首跑时两文件未齐属正常，本断言由 `10-up.sh` 覆盖 |

**WARN 级（仅提示，不阻断）：** Docker Hub 可达性（不可达则确认已配 registry mirror/加速器，否则起栈拉基础镜像会失败）；sudo 可用性；宿主 80/443 占用现状（占用者应为 Caddy 等既有站点——本实例 nginx 只绑回环 `localhost:${HTTP_PORT}`，不碰这两者）。

**内存：** 脚本只打印一行「未调优（默认参数）」——整套栈在默认参数下（mysql InnoDB buffer pool 默认 128MB、redis 小数据集、nginx 极轻、php-fpm 按 `docker/php/zz-prod.ini` 的 `memory_limit=256M` 逐 worker 计）常驻远低于机器内存，**在没有观测到压力之前不发明这项工作**；如有压力再议（两个 compose 文件均不可改，真要调也只能用不可改文件之外的手段）。

**Caddy 探测输出要记下两项：** 主配置路径（`--config`）与「是否含 `import /etc/caddy/Caddyfile.d/`」。前者定第 8 章的 reload 分支，后者定 drop-in 目录的绝对路径。

- **验证方法：** 退出码为 0（`echo $?`）。
- **回滚：** 只读脚本，无需回滚。

---

## 4. 代码上传（本机，push-code.sh）

**配置（一次写好，此后免 export）：** 在仓库根创建本套件的配置工作副本（`.gitignore` 已覆盖，**不入 git、不上服务器**）：

```bash
cd <仓库根>
cp scripts/anything/config.env.example scripts/anything/config.env
# 填入留空的三项：SERVER_HOST / SERVER_PUBLIC_IP / DEPLOY_USER（其余键的推荐默认值已带好）
chmod 600 scripts/anything/config.env
```

> **本套件永不读仓库根的 `.env.local`**——那里是 fastshop 实例的 `SERVER_HOST`/`DEPLOY_USER`，读它等于把 anything 的代码推到 fastshop 的服务器上。这是本套件刻意切断的一条链路。

**先预演、再实跑：**

```bash
./scripts/anything/push-code.sh --dry-run
```

- **预期输出与验证：** 脚本先渲染 nginx 片段并打印 `[OK] nginx 片段已渲染：...`，随后打印传输清单（stats）。清单中**不得出现** `php/.env`、`php/install.lock`、`php/runtime/`、`php/public/storage/`（服务器运行态文件），也**不得出现** `docker/nginx/prod.conf`、`scripts/anything/config.env`、`scripts/anything/out/`（本套件专有三条排除）。确认无误后实跑：

```bash
./scripts/anything/push-code.sh
```

- **为什么必须有 `--exclude='/docker/nginx/prod.conf'`（与渲染步骤是一对）：** 仓库里那份 `prod.conf` 的 CORS 白名单写的是 **fastshop** 的两个前端域名，白名单外一律回空串。少了这条排除，每次 rsync 都会把服务器上已渲染好（白名单＝anything 两个域名）的文件覆盖回另一实例的版本——**症状是 anything 前端全站跨域被拦、而接口本身完全正常**，极难定位。第 7 章的第八项验证（渲染标记门）就是为这个静默故障设的哨兵。
- **为什么 `config.env` 与 `out/` 也要排除：** 前者是本机配置（上服务器会出现第二份互相矛盾的配置），后者是渲染留档产物（真正要推的是单独推送的那一份）。
- **前置自检：** 脚本会先 ssh 探测对端 rsync 与 docker 可用，失败即提示先回第 3 章跑 `00-preflight.sh`。
- **本版不做删除式同步**（不清理服务器上本地已删除的文件），防止误删运行态。未来若引入删除式同步，上述排除清单必须原样保留。
- **回滚：** 本脚本幂等可重跑；误传时 git 检出旧版本后重新推送即可。

---

## 5. 服务器 env 与起栈（服务器，10-up.sh）

**第 0 步：镜像准备（本机 Mac 执行，服务器零编译）**

```bash
./scripts/anything/build-image.sh
```

- **原理：** 本机用 buildx 交叉构建 linux/amd64 成品镜像，`docker save | gzip` 经 SSH 流到服务器 `gunzip | docker load`，服务器全程零编译（服务器访问 Debian 源/pecl 极慢，本机构建是既定路径）。
- **预期输出与验证：** 脚本末行提示后到服务器执行 `docker images | grep "<PHP_IMAGE 值>"`，应见本实例的镜像 tag。
- **耗时提示：** 首次构建数分钟、传输视上行带宽；镜像层缓存，重跑仅传差异层。

**第一步：创建 `.env.deploy`**（在服务器 `~/anything` 下；该文件**永不入 git**，且 push-code 的 `.env*` 排除规则天然不上传、不覆盖）：

```bash
cd ~/anything
umask 077   # 随后创建的文件默认 600
# 三个数据库/Redis 口令与后台管理员密码：当场各生成一个强口令并只写盘
#（不进 shell 历史、不进命令行参数；base64 字符集不含双引号/反斜线，可安全通过第 6 章 step3 的 JSON 守门）
{
  for k in DB_ROOT_PASSWORD DB_PASSWORD REDIS_PASSWORD ADMIN_PASS; do
    printf '%s=%s\n' "$k" "$(openssl rand -base64 24)"
  done
  cat <<'EOF'
HTTP_PORT=8080
DEPLOY_ROOT=$HOME/anything
INSTANCE=anything
PHP_IMAGE=anything-php:8.3-fpm-redis6.3.0
ADMIN_USER=admin
EOF
} > .env.deploy
chmod 600 .env.deploy
```

- 四个保密值（三个口令 + 后台管理员密码）由 `openssl rand -base64 24` 当场生成、互不相同。**全部经文件写盘、不走命令行内联——内联赋值会留在 shell 历史里。**

**`.env.deploy` 键清单（A/B 两栏，逐键注明消费方与守门机制）：**

**A 栏——必须写入的键（9 个）：**

| 键 | 消费方 | 守门机制 |
| -- | ------ | -------- |
| `INSTANCE` | `-p` 的取值、容器/卷名前缀 | `build_cf` 空值即 `[FAIL]` 退出；`10-up.sh`/`30-verify.sh` 另有非空检查。**缺它 compose 的 `name:` 会静默接管，落到另一实例名下** |
| `DEPLOY_ROOT` | compose bind mount 宿主前缀 | `10-up.sh`/`20-install.sh`/`30-verify.sh`/`cf.sh` 各有缺省兜底；`00-preflight.sh` 用 `$HOME` 兜底。**缺失时 compose 插值会把宿主 `/php` 静默挂进容器** |
| `HTTP_PORT` | nginx 回环端口映射 | compose 内有缺省 `8080` |
| `PHP_IMAGE` | compose 的镜像 tag | `10-up.sh` 空值即 `[FAIL]`。**缺省时 compose 会回落到另一实例的镜像 tag** |
| `DB_ROOT_PASSWORD` | MySQL root | compose `${VAR:?}` 硬门（未注入即拒绝启动） |
| `DB_PASSWORD` | MySQL 应用账号 | 同上 |
| `REDIS_PASSWORD` | Redis requirepass | 同上 |
| `ADMIN_USER` | 安装向导 step3 的账号字段 | `20-install.sh` 有缺省 `admin` |
| `ADMIN_PASS` | 安装向导 step3 的密码字段 | 见 B 栏 |

**B 栏——脚本会 fail-fast 断言的键（4 个）：**

| 键 | 断言位置 |
| -- | -------- |
| `DB_ROOT_PASSWORD` / `DB_PASSWORD` / `REDIS_PASSWORD` | `10-up.sh` 的 `require_var` |
| `ADMIN_PASS` | `20-install.sh` 的 `require_var` |

> **一致性判据（可达方向）：** `server/*.sh` 里 `require_var` 的键集合必须是 A 栏的子集——**脚本要而手册没写 = 用户会漏填，这个方向必须为空**。反方向不要求相等：A 栏其余键（`INSTANCE`/`DEPLOY_ROOT`/`HTTP_PORT`/`PHP_IMAGE`/`ADMIN_USER`）各有缺省值，若也加 `require_var` 会让首跑在本该取缺省时报错，故只在上表注明守门机制，不额外新增断言。

- **MySQL 口令为「首初始化生效」（IN-07）：** `DB_ROOT_PASSWORD`/`DB_PASSWORD` 只在 MySQL 数据卷**首次创建**时定型；之后改 `.env.deploy` 不会改库口令（重跑起栈幂等、不重置数据）。改口令需进容器 `ALTER USER` 或全新重建（`down -v` 后重跑起栈+安装）。`REDIS_PASSWORD` 相反——requirepass 随容器重启即生效。

**第二步：注入环境变量并起栈：**

```bash
set -a; source .env.deploy; set +a
./scripts/anything/server/10-up.sh
```

- **前置与防护（脚本内置）：** `INSTANCE` 与三个数据库/Redis 口令、`PHP_IMAGE` 缺失即拒绝执行；`docker-compose.prod.yml` 缺失即提示先回第 4 章推代码；起栈前先跑 `config` 预检，**先判 project 名等于 `$INSTANCE`、再判无 override 痕迹**（3307/6380 端口或 zz-dev.ini），任一不过即拒绝起栈（P-01 双保险）。服务器无预构建镜像时拒绝执行并提示先在本机执行 `build-image.sh`；`ANYTHING_FORCE_BUILD=1` 仅供已配 registry mirror/加速器的环境回退服务器本地构建。
- **预期输出：** `[ OK ] -p + 双 -f 钉死生效（project 名 = anything，override 未混入）` → `[ OK ] 预构建镜像 ... 已存在——服务器零编译起栈` → `[ OK ] mysql healthy` → **五容器状态表**（nginx / php / queue / mysql / redis）→ `[ OK ] php/runtime 与 php/public/storage 已属 www-data(33:33)`。
- **权限段说明（为什么必须 chown）：** Linux 服务器 bind mount 没有 macOS Docker Desktop 的所有权虚拟化——php-fpm 以容器内 www-data（uid/gid 33）身份写运行日志/缓存（`php/runtime`）与用户上传文件（`php/public/storage`），首跑前必须把两目录属主交给 33:33。两目录已在 push-code 排除清单中，chown 不影响后续代码同步。
- **已知预期现象：** queue 容器在安装完成（第 6 章）前可能 crash-loop，属正常——安装后自愈（第 6 章脚本末尾显式重启），无需处理。
- **验证方法：** 脚本退出码 0 且五容器状态表全部为 running（queue 可能 Restarting，预期内）。
- **回滚：** `./scripts/anything/server/cf.sh down`（全新库、确认无数据要保留时可用 `down -v` 连数据卷一起清掉重来）。
- **改动含 nginx 配置时：** nginx 的 `default.conf` 是 bind mount，内容变化 compose 不感知、`up -d` 也不会重启它——推送渲染版 `prod.conf` 后须 `./scripts/anything/server/cf.sh restart nginx`（第 4/9 章相关步骤会再提醒）。

---

## 6. 安装向导（服务器，20-install.sh）

**前置：** 第 5 章完成，安装所需四容器（nginx/php/mysql/redis）在跑。**queue 容器此时通常处于 crash-loop（Restarting）状态，属预期**——安装完成前没有 `php/.env`；**queue 不纳入前置必检**（把它计入必检会让全新安装卡死），脚本末尾会自动重启它完成自愈。管理员账号密码已在第 5 章写入 `.env.deploy`——**同一 shell 重新注入后**直接跑脚本（口令不进命令行、不进 shell 历史）：

```bash
cd ~/anything
set -a; source .env.deploy; set +a
./scripts/anything/server/20-install.sh
```

- **幂等：** 检测到 `php/.env` 或 `php/install.lock` 已存在即提示「已安装」并零退出，重跑安全。
- **安装期权限行为（脚本自动完成，了解即可）：** 向导以容器 www-data(33) 身份在 `php/` 根写 `install.lock`，且 step2 会硬检测 `/public` 与 `/runtime` 可写——脚本先把 `php/` 与 `php/public` 属主临时调整为 www-data(33)，并做**三条容器内可写性自检**（显式 `--user www-data`，避免 exec 默认 root 经 CAP_DAC_OVERRIDE 绕过权限位造成的恒真假象；任一不过即按提示回第 5 章重跑权限段）。向导完成后**自动收回** `php/` 与 `php/public` 属主（`php/runtime`、`php/public/storage` 保持 33:33 不动），并把 `php/.env` 权限收紧为 600（该文件含 DB/Redis 口令与 JWT 密钥）。
- **口令字符集约束：** 口令含双引号或反斜线无法安全构造 step3 的 JSON body，脚本会直接拒绝——用 `openssl rand -base64 24` 生成即可（字符集不含这两者）。step3 的 JSON 经 `chmod 600` 临时文件传递（`-d @file`），避免口令随 curl 参数在进程表明文暴露。
- **预期输出：** `[ OK ] step1 协议页通过` → `[INFO] swoole 扩展未安装（提示项：php-fpm 模式不需要 think-swoole，不受影响）` → `[ OK ] step2 环境检测全过（swoole 提示项除外）` → `[ OK ] step3 安装完成（pure.sql 导入，管理员账号 admin）` → 权限收回 → `install.lock 存在` → `.env REDIS 口令行非空` → `.env DEBUG = false` → `.env 权限收紧为 600` → `queue 容器已重启（安装前 crash-loop 属预期，现已自愈）`，末行「安装完成并已锁定」。**step2 的 17 项里 swoole 一项显示「未安装」属正常**（php-fpm 模式不依赖 think-swoole），脚本按提示项放行。
- **`.env` 三处收口校验：** REDIS 口令行非空；`DEBUG = false`；权限 600。前两项在 grep 前先把 CR 归一化为 LF——向导产出的 `.env` 继承模板的**纯 CR 行尾**（全文无 `\n`），不归一化则 grep 永不命中（UAT 实证）。
- **验证方法：** 退出码 0；且 `curl -s http://localhost:8080/api/install/index?step=1` 返回内容含 `"errcode":-1`（ASCII 判据，见第 7 章）。
- **回滚（全新库场景）：** 删除 `php/.env` 与 `php/install.lock` 后可重跑本脚本；如需连库一起重来，先执行第 5 章回滚（`down -v`）再起栈。

---

## 7. 部署验证（服务器，30-verify.sh）

```bash
cd ~/anything
set -a; source .env.deploy; set +a   # redis/mysql 探针需要 REDIS_PASSWORD/DB_PASSWORD
./scripts/anything/server/30-verify.sh
```

**八项全 PASS 的判定标准：** ① 五容器 running ② shop API `/api/common/config/base` 返回 `code:0` ③ 安装向导重访返回「已安装」（`errcode:-1`，install.lock 守卫生效）④ `/install/index.php` 返回 404（渲染版 prod.conf 的 `^~ /install` 生效）⑤ redis-cli 认证 ping 得 PONG ⑥ mysql 表计数 > 100（pure.sql 基线 167 张）⑦ queue 日志尾部目测无持续报错 ⑧ **`docker/nginx/prod.conf` 首行是本实例的渲染标记**。

- **第八项守的是什么：** 它守「仓库里那份冻结版把渲染版覆盖回去」这一**静默故障**——症状是 anything 前端跨域全拦（CORS 白名单写的是另一实例的域名），而接口本身正常。渲染标记（`push-code.sh` 写入的首行）是唯一可信证据；命中即说明服务器上挂的是本实例白名单的版本。
- **本脚本全部为服务器回环探针**，此时公网尚未开放。
- **预期输出：** 末行「八项验证全部 PASS——后端链路就绪，可继续手册第 8 章」。
- **回滚：** 只读脚本，无需回滚；未全 PASS 按输出的 `[FAIL]` 项对照第 12 章排查。

---

## 8. Caddy drop-in 上线（服务器，公网开放）

**这是把后端暴露到公网的一步——故意排在安装锁定之后（见第 0 章 CR-01 说明）。**

**前置（两个都必须满足）：**

1. **DNS 判据通过**——本机 `./scripts/anything/dns-check.sh` 退出码 0（api 等于服务器 IP 且不等于通配基线）。**本实例不接受「能解析」当证据**（父域通配记录指向另一台服务器，见第 2 章）。
2. 第 5–7 章已完成：栈在跑、`php/install.lock` 存在（安装向导已对任何人关闭）。

### 8.1 落地方式：drop-in 目录（与 fastshop 的「追加」不同）

目标机的主 Caddyfile 只做一行 `import /etc/caddy/Caddyfile.d/*.caddyfile`。把本套件的片段文件**放进 drop-in 目录**——它是独立文件，**不追加进任何既有站点段、不改动既有文件一个字节**（同机还托管其他生产站点）。drop-in 目录的绝对路径用第 3 章 preflight 的探测输出。文件名由本机 `config.env` 的 `CADDY_SNIPPET` 键给出（缺省 `30-anything.caddyfile`，编号越大加载越晚）。

**交付形态是占位符：** 片段里的站点块域名写的是 `<API_DOMAIN>`。落地时替换为**本机 `config.env` 的 `API_DOMAIN` 值**，并把 `reverse_proxy` 的端口与服务器 `.env.deploy` 的 `HTTP_PORT` 对齐（缺省 `8080`）。**未替换前 `caddy validate` 会直接失败**——这正是 validate 挡在 reload 前面的意义（设计内的安全落点，不是故障）。

### 8.2 Ansible 托管风险（必读）

目标机的 Caddyfile 首行是 Ansible 托管签名、`~/` 下存在 `.ansible`。「放进 drop-in 目录」只是**立即可生效**：

- **必须同时把它同步进 Ansible 源**（playbook 的对应模板/文件列表），否则**下次 playbook 运行会把手工文件删掉**——HTTPS 段在一次例行运维后突然消失。
- 行动项：把 drop-in 文件内容加进 playbook 的对应模板（或文件清单），使 Ansible 成为它的来源。
- 第 3 章 preflight 会因检测到托管签名而打 `[WARN]`（不阻断——阻断也解决不了，只会让人绕过脚本）。

### 8.3 生效与验证（零停机）

先生效前校验，再 reload（两分支按 preflight 探测到的托管方式选一）：

```bash
sudo caddy validate --config <主 Caddyfile 路径>     # 校验通过再 reload
sudo caddy reload   --config <主 Caddyfile 路径>     # 分支一：直接指定配置
sudo systemctl reload caddy                          # 分支二：systemd 托管
```

- **预期输出：** `validate` 无报错；`reload` 无报错；证书数秒内自动签发。
- **验证方法（本机执行，此时必须为 200）：**

```bash
curl -s -o /dev/null -w '%{http_code}\n' https://<API_DOMAIN 值>/api/common/config/base   # 必须 200
curl -v -o /dev/null https://<API_DOMAIN 值>/api/common/config/base                       # 查看证书链
```

栈已起、已安装，第一个命令必须返回 **200**。若 502：回第 5 章查容器状态；若证书报错：先跑 `dns-check.sh` 确认 A 记录真已生效（而非被通配吃掉）。

**注意探针一律用 GET，不要用 `-I`（HEAD）**：ThinkPHP 开了 `url_route_must`，路由仅以 GET 注册（框架不给 HEAD 做映射），HEAD 请求不匹配任何路由会渲染 **500**——那是框架行为，不代表服务异常。

- **回滚：** 从 drop-in 目录删掉该文件 → 再次 `validate` + `reload`。

---

## 9. 前端发布（本机：构建 → OSS → CDN）

### 9.1 本套件的构建机制：`.env.production.local` 覆盖（不碰两个既有 `.env.production`）

两个前端目录里的 `.env.production` 属于**另一个实例**（fastshop）的线上配置——改它就等于改另一实例的线上行为。本套件因此走 Vite 的覆盖机制：

```bash
./scripts/anything/build-admin.sh    # 生成 .env.production.local（本实例域名）→ 守门断言 → npm ci → npm run build → 产物断言 → trap 清理
./scripts/anything/build-h5.sh       # 同上，另加 VITE_STATIC_RESOURCE 守门
```

- **`trap` 为什么是关键：** Vite 的 `.env.production.local` 优先级**高于** `.env.production`。该文件一旦残留，fastshop 的下一次构建会在其自身守门断言（只查 `.env.production`）通过的情况下**静默打进 anything 的域名**并上线。脚本生成即注册 `trap ... EXIT INT TERM` 无条件删除（覆盖失败与中断路径，方向永远是「不残留」）。
- **守门断言查的是「生效值」**（刚生成的 `.local`），不是 `.env.production`；三条分别为 API 地址、API 前缀、静态资源完整 URL（`VITE_STATIC_RESOURCE` 必须是带协议的完整 URL：`staticResource()` 用 `isUrl()` 判定，值不是 URL 时会退化成拼到 API 域名上，而生产 vhost 是 API-only，必然 404、全站图标不显示）。
- **产物断言：** 产物 js 必须命中本实例 API 域名——该值只可能来自本次生成的 `.local`（同目录 `.env.production` 里是另一实例的域名）。
- **两实例共用产物目录的纪律（第 3 条新风险）：** `view/Tigshop-Admin/admin-dist/`、`view/Tigshop-Uniapp/dist/build/h5/` 是同一份，**构建与上传必须配对**，不要在两实例之间交叉执行。一键发布脚本（`deploy-admin.sh` / `deploy-h5.sh`）是唯一强制配对的路径；`oss-upload.sh` 的上传前新鲜度门会拒绝上传「不含本实例域名」的产物作为兜底。
- **小程序端明确超出本次范围：** 微信小程序需独立 AppID + 小程序后台的服务器域名白名单 + 校验文件，属小程序后台配置，本套件不产出该构建脚本。

### 9.2 发布（二选一）

方式 A —— 一键发布（推荐，一端一条命令，构建 → 上传 → 刷新全自动）：

```bash
./scripts/anything/deploy-admin.sh   # Admin 全流程：构建 → 上传到 ADMIN_BUCKET → 刷新 admin 域名
./scripts/anything/deploy-h5.sh      # H5 全流程：构建 → 上传到 H5_BUCKET → 刷新 h5 域名
```

方式 B —— 分步执行（需要对单个环节控制时；`oss-upload.sh`/`cdn-refresh.sh` 可加 `admin` 或 `h5` 参数只做一端）：

```bash
./scripts/anything/build-admin.sh    # 生成 .local → 守门 → npm ci → npm run build → 产物断言
./scripts/anything/build-h5.sh       # 同上（build:h5）
./scripts/anything/oss-upload.sh     # 前置四检（含新鲜度门）→ aliyun oss cp 双 bucket（增量）→ ls 抽查 index.html
./scripts/anything/cdn-refresh.sh    # profile 前置探测 → 两域名各一次 RefreshObjectCaches 目录级刷新
```

- **预期输出：** 构建脚本末行给出产物目录；`oss-upload` 抽查到两个 bucket 的 `index.html` 对象；`cdn-refresh` 打印 2 个 `RefreshTaskId`（可在阿里云 CDN 控制台核对）。
- **前置失败指引：** 缺 Node.js 先装 Node；缺 `aliyun` CLI 或 profile 未配置 回第 1.4 节。
- **验证方法（P-09 检验，本机无痕窗口或 curl，域名换成 config 值）：**

```bash
curl -s -o /dev/null -w '%{http_code}\n' https://<H5_DOMAIN 值>/
curl -s -o /dev/null -w '%{http_code}\n' https://<ADMIN_DOMAIN 值>/
curl -s -o /dev/null -w '%{http_code}\n' https://<H5_DOMAIN 值>/pages/index/index   # 深链，必须 200
```

三个都必须返回 **200**（深链返回 404 状态码 = 第 1.1 节「错误文档响应码 200」漏配，回该节修正后再跑一次 `cdn-refresh.sh`）。

### 9.3 CORS 端到端判据（本套件最关键的一条验收）

**唯一可信证据：** 带 `Origin` 头的请求，返回的 `Access-Control-Allow-Origin` 必须**回显同一个值**（白名单命中）。把 `Origin` 换成 H5 域名与后台域名各做一次：

```bash
curl -s -o /dev/null -D - -H 'Origin: https://<H5_DOMAIN 值>' https://<API_DOMAIN 值>/api/common/config/base | grep -i 'access-control-allow-origin'
```

- 输出应等于 `Access-Control-Allow-Origin: https://<H5_DOMAIN 值>`。**空值或缺失 = 服务器挂的 prod.conf 白名单不是本实例的两个域名**（十有八九是仓库里那份覆盖了渲染版）——回第 4 章重跑 `push-code.sh` 并 `cf.sh restart nginx`，再用第 7 章第八项确认渲染标记。
- 若浏览器报「multiple values」：服务器挂的不是渲染版 prod.conf，或 `fastcgi_hide_header` 屏蔽未生效（该段在模板里逐字保留）。

- **回滚：** OSS 控制台回退历史版本，或本机 git 检出旧版本后重跑 构建 → `oss-upload.sh` → `cdn-refresh.sh` 重新上传旧产物并刷新。

---

## 10. 运维与调试（服务器）

**统一约定：** 服务器侧 compose 维护统一用包装脚本（任意 shell 可用——zsh 不做变量分词、勿用 `CF=...; $CF` 写法；自动注入 `.env.deploy`、`-p` 与双 `-f` 钉死）：

```bash
cd ~/anything
./scripts/anything/server/cf.sh <compose 子命令与参数>    # 例：cf.sh ps / cf.sh logs -f php / cf.sh restart nginx
```

五类调试入口：

| 目的 | 命令 | 预期 |
| ---- | ---- | ---- |
| 容器状态 | `./scripts/anything/server/cf.sh ps` | 五容器状态表 |
| 看日志 | `./scripts/anything/server/cf.sh logs -f nginx`（可换 php / queue / mysql / redis） | 滚动日志，Ctrl-C 退出 |
| 进容器 shell | `./scripts/anything/server/cf.sh exec php bash` | 进入 php 容器（`exit` 退出） |
| 连数据库 | `./scripts/anything/server/cf.sh exec mysql mysql -uroot -p"$DB_ROOT_PASSWORD" tigshop`（先 `set -a; source .env.deploy; set +a`） | mysql 交互提示符 |
| 连 Redis | `./scripts/anything/server/cf.sh exec redis redis-cli -a "$REDIS_PASSWORD"` | redis-cli 提示符，`ping` 得 PONG |

**代码更新后的生效方式（PHP 层）：** 本机改码后一条命令即可：

```bash
./scripts/anything/deploy-server.sh    # = push-code.sh（rsync 增量 + 渲染推送）+ 远端重启 php/queue
```

（分步等价写法：第 4 章 `push-code.sh` 增量上传 → 服务器执行 `./scripts/anything/server/cf.sh restart php queue`。）生产 `zz-prod.ini` 的 **opcache 不查时间戳**，必须重启 php 容器才加载新代码；queue 的 listen 模式每任务起子进程，重启后与 php 同版。**若改动含 nginx 配置（如渲染版 prod.conf），另需在服务器执行 `./scripts/anything/server/cf.sh restart nginx`**。

**路由诊断对照探针法（继承的实证模式）：** ThinkPHP 开了 `url_route_must`，**未知路由也渲染 500 而非 404**——看到一个 500 不要直接断定控制器异常。用对照探针区分：

```bash
curl -s -o /dev/null -w '%{http_code}\n' http://localhost:8080/api/common/config/base   # 已知存在路由，应 200
curl -s -o /dev/null -w '%{http_code}\n' http://localhost:8080/api/definitely/not-exist  # 已知不存在路由
```

目标路由与「不存在路由」状态码/页面形态一致 = 路由不存在（框架行为）；「已知路由」200 而目标路由 500 = 目标控制器异常，进容器看 php 日志。

---

## 11. 回滚总表

| 步骤 | 回滚动作 |
| ---- | -------- |
| 控制台准备（第 1 章） | 控制台改回/解绑即可，无破坏性 |
| DNS（第 2 章） | 删除记录 |
| preflight（第 3 章） | 只读，无需回滚 |
| 代码上传（第 4 章） | 幂等可重跑；git 检出旧版本重新推送 |
| 起栈（第 5 章） | `./scripts/anything/server/cf.sh down`；全新库可 `down -v` 连数据卷重来 |
| 安装向导（第 6 章） | 删 `php/.env` + `php/install.lock` 后重跑（全新库场景） |
| 验证（第 7 章） | 只读，无需回滚 |
| Caddy（第 8 章） | 删除 drop-in 文件 → `caddy validate` → `reload`（零停机）。**若已同步进 Ansible 源，需同时回退源侧**，否则下次 playbook 会把它带回来 |
| 前端发布（第 9 章） | OSS 版本回退 或 重新上传旧产物 + `cdn-refresh.sh` 刷新 |
| 数据卷 | `./scripts/anything/server/cf.sh down -v`（**数据全毁**，仅全新部署确认可弃时用） |

---

## 12. 故障排查附录

| 现象 | 判据/原因 | 处理 |
| ---- | --------- | ---- |
| 前端全站跨域被拦，但接口本身正常 | 服务器挂的 `prod.conf` 是仓库里那份（CORS 白名单＝另一实例的两个域名），渲染版被覆盖回去了 | 本机 `./scripts/anything/push-code.sh` → 服务器 `./scripts/anything/server/cf.sh restart nginx` → 第 7 章第八项确认渲染标记；用第 9.3 节的 `Origin` 头 curl 复核 |
| `dns-check.sh` 结果可疑 / 域名解析到另一台服务器 | 父域 `*` 通配 A 记录替本实例域名作答（「能解析」毫无意义）；或本机 `dig` 被代理劫持 | 只信 `dns-check.sh`（DoH + 通配基线）与 `curl --resolve` 服务层探针；不要用 `dig` 做判断（第 2 章） |
| 浏览器报 CORS「multiple values」 | 上游中间件硬编码的 `*` 与 server 层白名单同时签发（`fastcgi_hide_header` 屏蔽未生效） | 确认服务器挂的是渲染版 `prod.conf`；改后 `cf.sh restart nginx` |
| 浏览器报请求头不被允许类 CORS 错误（ACAO 正常） | 预检响应的 `Access-Control-Allow-Headers` 未覆盖前端自定义请求头（如登录带的 `X-CSRF-Token`） | 模板里那份名单是上游中间件名单的超集，逐字保留；如上游新增头，同步改本套件模板后重走 push-code |
| 产物混用了另一实例 | 构建与上传不配对（两实例共用同一份产物目录） | `oss-upload.sh` 的新鲜度门会拒绝上传；重跑本套件对应的 `build-*.sh` 后再上传，或直接用一键发布脚本 |
| 验证码/JWT/队列全异常但无明显报错 | `php/.env` 的 REDIS 口令行为空（向导 redispwd 未写入） | 检查该行为空 → 确认 `REDIS_PASSWORD` 已注入后重跑 `20-install.sh`（其收口校验会拦截空口令） |
| 双前端域名 HTTPS 证书报错 | 免费证书 3 个月到期 | 按第 1.3 节季度续期步骤换证；用到期自查命令确认 `notAfter` |
| 安装向导 step2 可写性检测失败 | 宿主目录属主未交给 www-data（uid 33） | 重跑 `10-up.sh` 权限段，或手工 `sudo chown -R 33:33 php/runtime php/public/storage`（安装期还需 `php` 与 `php/public`，向导完成后收回） |
| `20-install.sh` 报某容器未在运行 | 前置四容器清单为 nginx/php/mysql/redis；queue 安装前 crash-loop 属预期、不纳入必检 | 确认报错的是四容器之一并先 `10-up.sh`；queue 的 Restarting 无需处理，脚本末尾会重启自愈 |
| `20-install.sh` 报 step2 未通过项含 swoole | swoole 是向导 step2 的提示项（php-fpm 模式不需要 think-swoole） | 仓库版已放行该提示项（门禁仅对非 `swoole_ext` 的未通过项报错）；若服务器是旧副本，按本仓库版本重新 push-code |
| `-p` 未生效 / project 名不对 | 裸跑了不带 `-p` 的 compose 命令，或 Compose 版本行为变化 | 立即 `./scripts/anything/server/cf.sh down`（它会带上 `-p`），此后一切命令用 cf.sh；第 3/5 章的断言会先挡下 |
| compose 输出出现 3307/6380 或 zz-dev.ini | 裸跑了不带双 `-f` 的 compose 命令，override 混入 | 同上：立即 `cf.sh down`，此后一切命令用 cf.sh |
| `10-up.sh` 报「服务器无镜像」 | 服务器本地镜像库没有 `PHP_IMAGE` 的 tag | 本机执行 `./scripts/anything/build-image.sh` 交叉构建并传输（服务器零编译）；仅当确有 registry mirror/加速器时用 `ANYTHING_FORCE_BUILD=1` 回退本地构建 |
| `10-up.sh` 报 `PHP_IMAGE` 未设置 | `.env.deploy` 缺该键——compose 缺省会回落到**另一实例**的镜像 tag | 按第 5 章 A 栏补齐 `.env.deploy` 后重跑 |
| 深链刷新返回 404 状态码（内容正常） | OSS 静态托管「错误文档响应码」未选 200 | 回第 1.1 节补配，再跑 `cdn-refresh.sh` |
| 部署后 API 500，不确定路由还是代码 | ThinkPHP `url_route_must` 下未知路由也 500 | 用第 10 章对照探针法区分 |
| 公网 `curl -sI`（HEAD）返回 500，GET 正常 | ThinkPHP 路由仅以 GET 注册、框架不给 HEAD 做映射 | 属框架行为，非服务异常；探针一律用 GET |
| 改了 `.env.deploy` 的 DB 口令但应用连不上库 | MySQL 口令首初始化定型，改 env 不改库 | 进容器 `ALTER USER` 同步，或全新库 `down -v` 后重建（第 5 章说明） |
| `oss-upload.sh` 报 403「must be addressed using the specified endpoint」 | 请求签名账号与 bucket 所属账号不一致，或地域不符 | 确认 profile 用的是本项目账号（第 1.4 节重配） |
| 起栈时 Caddy 段被 playbook 删掉 | Ansible 托管 Caddy，手工 drop-in 未同步进源 | 按第 8.2 节把内容加进 playbook 的对应模板/文件列表后重放 |

---

## 13. 收尾

1. **AccessKey 轮换（安全收口）：** 部署与验收全部通过后，立即到阿里云控制台轮换本次部署使用的 AccessKey——它可能曾以明文出现在对话记录或终端历史中。轮换后更新 `aliyun configure --profile <ALIYUN_PROFILE 值>` 的凭证，并重跑一次 `oss-upload.sh` 与 `cdn-refresh.sh` 的前置检查确认可用。
2. **Caddy drop-in 同步进 Ansible 源**（若第 8.2 节确认目标机是 Ansible 托管形态）——这是最后一项运维动作，漏了它下次 playbook 运行会把 HTTPS 段删掉。
3. **把本次部署的实际值归档**：`config.env`（本机，已被 gitignore）与服务器 `.env.deploy`（600 权限）——**两者都不要进 git**，口令只存在于后者。
