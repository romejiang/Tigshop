# Tigshop 官方文档（离线镜像）

镜像自 tigshop.com 文档中心（2026-09-19），共两套课程：

| 课程 | 篇数 | 入口 | 用途 |
|------|------|------|------|
| **安装部署教程 (tigshop-php)** | 25 | `docs/www.tigshop.com/course/tigshop-php/index.html` | **部署首要参考**：MacOS 本地部署、Docker 部署(BETA)、宝塔部署、安装向导、手动 .env + 导库、微信小程序打包发布、PC SSR 部署、部署 FAQ |
| **开发文档 (tigshopkf)** | 35 | `docs/www.tigshop.com/course/tigshopkf/index.html` | 二次开发参考：系统结构、数据库结构、前端 PC/Uniapp 开发规范 |

所有链接已转换为本地相对路径，可完全离线浏览。图片等静态资源来自 `oss.tigshop.com` 镜像目录。

## 重新同步

如需更新到最新版本，重新运行（更换 URL 可同步另一套课程）：

```bash
wget --mirror --convert-links --adjust-extension --page-requisites --no-parent \
  --span-hosts --domains=www.tigshop.com,oss.tigshop.com,tigshop-cdn.oss-cn-beijing.aliyuncs.com \
  --execute robots=off --wait=0.2 --random-wait \
  --directory-prefix=docs \
  "https://www.tigshop.com/course/tigshop-php/index"   # 或 .../tigshopkf/index
```

（`--mirror` 带时间戳判断，只下载有变化的文件。）

## 其他官方文档（未镜像，仅记录地址）

| 文档 | 地址 |
|------|------|
| 使用文档 | <https://www.tigshop.com/course/tigshop/index> |
| JAVA 安装教程 | <https://www.tigshop.com/course/tigshop-java/index> |
| 接口文档 | <https://www.tigshop.com/course/> |
| 技术社区 | <https://www.tigshop.com/forum/> |

如需把以上任一份也镜像到本地，运行同样命令并更换 URL 即可。
