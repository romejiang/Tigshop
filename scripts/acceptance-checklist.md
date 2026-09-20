# FastShop 端到端验收清单（Phase 2 部署完成判据）

> 依据：02-CONTEXT.md D-00 + 02-RESEARCH.md Pattern 5 / C-7。用法：按 `scripts/README.md` 完成全部部署后，本清单一到五组**逐条勾选**；全部打勾即端到端验收通过。任一条目不符，把现象回贴给 Claude 排错。
> 命令约定：服务器侧命令先 `cd ~/fastshop`，compose 操作统一用 `./scripts/server/cf.sh <子命令>`（双 -f 钉死 + 自动注入 .env.deploy，任意 shell 可用）；探针类命令需先 `set -a; source .env.deploy; set +a` 注入口令。写法与 `scripts/server/30-verify.sh`、README 运维章节逐字一致。

## 一、服务器侧（在服务器执行）

- [ ] `./scripts/server/30-verify.sh` 七项全 PASS（五容器 running / shop API code:0 / 向导重访「已安装」/ `/install/index.php` 404 / redis 认证 PONG / mysql 表计数 > 100 / queue 日志无持续报错），末行打印「七项验证全部 PASS」
- [ ] `curl -s -o /dev/null -w '%{http_code}\n' https://api.shop.everythingisnumber.cn/api/common/config/base` 返回 **200**（DEPLOY-02 的 api 侧 + DEPLOY-05 的可访问性；探针用 GET——`-I`/HEAD 在 `url_route_must` 下不匹配 GET 路由会渲染 500，属框架行为）
- [ ] `curl -v -o /dev/null https://api.shop.everythingisnumber.cn/api/common/config/base` 输出可见有效证书链（subject/issuer 正常，curl 无证书报错）——Caddy 自动签发生效

## 二、前端侧（任意浏览器，建议无痕窗口）

- [ ] `https://h5.shop.everythingisnumber.cn/` 返回 200 且页面渲染正常
- [ ] `https://admin.shop.everythingisnumber.cn/` 返回 200 且页面渲染正常
- [ ] 深链 `https://h5.shop.everythingisnumber.cn/pages/index/index` 直接访问/刷新返回 **200**（非 404 状态码）且渲染正常——P-09 检验（若 404 状态码：回 README 第 1.1 节补「错误文档响应码 200」并重跑 `cdn-refresh.sh`）
- [ ] 浏览器 DevTools → Network：页面加载与接口调用无任何 CORS 报错

## 三、CORS 实测（本机终端，DEPLOY-05/D-11/P-02）

- [ ] 以 H5 源发 OPTIONS 预检：
  `curl -s -o /dev/null -D - -X OPTIONS -H 'Origin: https://h5.shop.everythingisnumber.cn' -H 'Access-Control-Request-Method: GET' https://api.shop.everythingisnumber.cn/api/common/config/base`
  预期：响应头精确回显 `Access-Control-Allow-Origin: https://h5.shop.everythingisnumber.cn`，且全文**仅一个** ACAO 头
- [ ] 以 Admin 源发同一 OPTIONS 预检（Origin 换 `https://admin.shop.everythingisnumber.cn`），预期同上：精确回显对应源、仅一个 ACAO 头
- [ ] **登录形态预检（覆盖自定义头）**：`curl -s -o /dev/null -D - -X OPTIONS -H 'Origin: https://admin.shop.everythingisnumber.cn' -H 'Access-Control-Request-Method: POST' -H 'Access-Control-Request-Headers: authorization,content-type,x-client-type,x-csrf-token' https://api.shop.everythingisnumber.cn/adminapi/login/signin | grep -i access-control-allow-headers` —— 输出须包含 `X-CSRF-Token`（登录请求的自定义头；缺它浏览器会报「request header field not allowed」而登录失败）
- [ ] 以非法源发 OPTIONS 预检：
  `curl -s -o /dev/null -D - -X OPTIONS -H 'Origin: https://nonexistent.example' -H 'Access-Control-Request-Method: GET' https://api.shop.everythingisnumber.cn/api/common/config/base`
  预期：响应**不含** `Access-Control-Allow-Origin` 头（白名单外源拒发）

## 四、业务链路（DEPLOY-05）

- [ ] H5 端注册一个新账号成功
- [ ] 浏览商品：商品列表可见（pure.sql 自带 4 个已上架演示商品），商品详情可打开
- [ ] 下单成功（支付环节跳过——微信支付属 v2 PAY-01 范围）
- [ ] Admin 后台以安装时设定的账号登录成功，订单列表中可见刚下的那笔订单

## 五、队列与防护（含可调试，DEPLOY-03/DEPLOY-06/DEPLOY-04）

**超时关单 1 分钟观察法（DEPLOY-03 端到端）：**

- [ ] Admin 后台把「超时未支付自动取消」时间设为 **1 分钟**
- [ ] H5 再下一单且不支付；服务器执行 `./scripts/server/cf.sh logs -f queue`，1 分钟内观察到 `OrderCancelJob` 被消费
- [ ] 该订单状态流转为「已取消」（Admin 订单列表或数据库可查）

**部署层防护（DEPLOY-06）：**

- [ ] `curl -sI https://api.shop.everythingisnumber.cn/install/index.php` 返回 **404**（生产 nginx `^~ /install` 屏蔽生效）
- [ ] `curl -s 'https://api.shop.everythingisnumber.cn/api/install/index?step=1'` 返回内容含「已安装」字样（install.lock 守卫生效）
- [ ] 故意请求一条不存在的 API 路由（如 `curl -s https://api.shop.everythingisnumber.cn/api/definitely/not-exist`）：响应不含 PHP 堆栈/文件路径明细（`DEBUG = false` 证据；注意 ThinkPHP `url_route_must` 下未知路由渲染 500 属框架行为，判据是**无堆栈明细**，不是状态码）

**可调试（DEPLOY-04，逐条实操一次）：**

- [ ] `./scripts/server/cf.sh logs --tail 50 php` 有日志输出
- [ ] `./scripts/server/cf.sh exec php bash` 能进入容器 shell（`exit` 退出）
- [ ] `./scripts/server/cf.sh exec mysql mysql -uroot -p"$DB_ROOT_PASSWORD" tigshop` 进入 mysql 提示符，`SHOW TABLES;` 可见 100+ 张表（pure.sql 基线 167 张）
- [ ] `./scripts/server/cf.sh exec -T redis redis-cli -a "$REDIS_PASSWORD" ping` 返回 `PONG`
- [ ] `./scripts/server/cf.sh restart php queue` 后 `./scripts/server/cf.sh ps` 仍五容器 running（rsync 更新代码后的标准生效动作）

---

**全部勾选完成 = Phase 2（DEPLOY-01..06）端到端验收通过。** 之后请执行 `scripts/README.md` 第 13 章的 AccessKey 轮换。
