## 阿里云 CDN 创建与优化 Runbook

本文用于在阿里云上为 OSS 静态站点创建并优化 CDN 加速域名，默认场景为同账号、国内加速、私有 OSS Bucket。它是可重复执行的操作规程，不是某次操作的日志。文中的命令均为示例：实际执行前必须确认当前 shell 中的占位符已经替换为目标环境的真实值，并完成对应章节的只读检查；不得在未审查的情况下整段照跑。

总原则是：**先盘点、再筛选、后写入；每次写入后都回读目标资源。** 命令返回成功只代表请求被受理，不代表配置已经生效，更不代表业务可用。任何归属验证、源站、权限或证书门禁失败时，都应停止在当前阶段，不得带着未决问题继续后续配置。

### 1. 参数、占位符与 everything profile

**适用范围与前置条件**

- 目标是由 OSS 托管的静态站点；示例采用 `web` 业务类型和 `domestic` 加速区域。其他业务类型、加速区域或源站形态必须重新评估参数，不可直接套用。
- 执行者已安装阿里云 CLI，且本机已有名为 `everything` 的可用 profile。profile 只负责复用本机已有认证；不得读取、打印或转录其配置文件，也不得把 AccessKey、账号 ID、私钥或其他认证信息写入命令、参数表、输出摘录或仓库文件。
- 已确认目标根 DNS 区域由当前操作账号管理，或能够在实际 DNS 服务商处完成等价操作。下文 `alidns` 写入示例仅适用于阿里云 DNS；使用其他 DNS 服务商时，必须在其控制台或 API 中完成等价步骤。
- 已确认目标域名的备案、内容合规和证书要求。域名归属、DNS 解析、CDN 配置、OSS 授权和 HTTPS 证书是不同门禁，不能相互替代。
- 本文假设 `${CDN_DOMAIN}` 是 `${ROOT_DOMAIN}` 下的主机名，并为其准备独立 CNAME。根域名本身的 CNAME 限制或其他 DNS 托管形态不在本流程内。

**参数表**

| 占位符 | 含义 | 安全获取方式 |
| --- | --- | --- |
| `${ROOT_DOMAIN}` | 根 DNS 区域，也是归属 TXT 和 CNAME 记录所属的区域 | 从 DNS 服务商的区域列表确认，不从参考配置猜测 |
| `${CDN_DOMAIN}` | 本次要创建和配置的目标 CDN 加速域名 | 由目标站点发布方案确定，创建后始终以此为目标回读 |
| `${REFERENCE_CDN_DOMAIN}` | 仅用于只读盘点的既有 CDN 域名 | 由执行者明确指定；它不是批量写入的目标 |
| `${CNAME_TARGET}` | 阿里云分配给目标加速域名的 CNAME 目标 | 只在 `DescribeCdnDomainDetail` 返回非空 `Cname` 后取得 |
| `${OSS_BUCKET}` | 目标私有 OSS Bucket 名称 | 从目标 OSS 资源清单确认，不能沿用参考域名源站 |
| `${OSS_ENDPOINT}` | AddCdnDomain 的 OSS 源站地址，不带协议和路径 | 根据目标 Bucket 与区域确认，并核对它确实对应 `${OSS_BUCKET}` |
| `${RR}` | `${CDN_DOMAIN}` 在 `${ROOT_DOMAIN}` 区域内的主机记录名 | 根据目标完整域名与根区域关系计算，写入前检查既有记录 |
| `${VERIFY_CONTENT}` | 根域名归属验证的 TXT 值 | 只从 `cdn DescribeVerifyContent` 的本次响应取得 |
| `${CERT_ID}` | 目标域名可用证书在证书服务中的 ID | 从独立证书清单确认覆盖目标域名后取得，不复制参考证书 ID |
| `${CERT_REGION}` | 目标证书所在区域 | 与 `${CERT_ID}` 的证书清单一同确认 |
| `${OBJECT_PATH}` | 已存在、用于私有回源验证的对象路径，不带前导 `/` | 在目标 Bucket 中选择无敏感内容的测试对象 |
| `${BUSINESS_URL}` | 最终业务验证 URL | 由目标发布入口生成；HTTP 或 HTTPS 必须与当前证书状态一致 |

所有 `aliyun` 示例都显式携带 `--profile everything`，多行命令中的续行符也属于同一条命令。不得为了省略该参数而退回默认 profile，也不得在示例中改用具名凭证。

**任何写入之前的创建预检**

先确认根区域存在，再完整盘点既有解析记录；记录较多时必须翻页，不能只看第一页：

```bash
aliyun alidns DescribeDomainInfo --DomainName "${ROOT_DOMAIN}" --profile everything
```

```bash
aliyun alidns DescribeDomainRecords --DomainName "${ROOT_DOMAIN}" --PageNumber 1 --PageSize 100 --profile everything
```

检查结果至少回答以下问题：

1. `${ROOT_DOMAIN}` 是否为预期根区域，且当前身份具备后续解析管理能力。
2. `${RR}` 是否已有 A、AAAA、CNAME 或其他冲突记录。
3. `verification` 是否已有来源不明的 TXT 记录。
4. 是否存在其他会影响本次发布的记录或解析线路。

发现冲突或无法确认归属的记录时停止，先查明用途。**绝不盲目覆盖、删除或更新既有冲突 RR。** 只有预检完成且后续写入目标明确，才进入归属验证。

### 2. DNS 根域名归属验证

归属验证必须在 `AddCdnDomain` 之前完成。本流程使用 DNS 方式验证根域名，并把验证成功作为创建加速域名的硬门禁。

先获取本次验证值。该接口只提供归属验证所需内容，不是 CNAME，也不应被解释为创建成功：

```bash
aliyun cdn DescribeVerifyContent --DomainName "${ROOT_DOMAIN}" --profile everything
```

将返回值安全地赋给当前 shell 的 `${VERIFY_CONTENT}`，再次核对第 1 节的既有记录后，在根区域添加 RR 为 `verification` 的 TXT 记录：

```bash
aliyun alidns AddDomainRecord --DomainName "${ROOT_DOMAIN}" --RR verification --Type TXT --Value "${VERIFY_CONTENT}" --TTL 600 --Line default --profile everything
```

如果同名记录已经存在，不得直接覆盖或删除；先确认它是否属于当前验证流程以及能否共存。无法确认时停止并人工审查。

通过公共递归 DNS 检查 TXT 是否已经可查询：

```bash
dig @223.5.5.5 +short TXT verification.${ROOT_DOMAIN}
```

返回内容应与 `${VERIFY_CONTENT}` 一致；比较时忽略 TXT 展示所需的引号，但不能忽略实际字符差异。未返回、只返回旧值或值不一致时，先排查权威 DNS、缓存和记录所属区域，不进入下一步。

公共 DNS 值核对无误后，对**根域名**发起归属验证：

```bash
aliyun cdn VerifyDomainOwner --DomainName "${ROOT_DOMAIN}" --VerifyType dnsCheck --profile everything
```

本流程故意验证 `${ROOT_DOMAIN}`，而不是用 `${CDN_DOMAIN}` 替代。子域名验证失败并不能证明根域名归属失败，因此不得因子域名路径失败就跳过根域名验证，也不得反过来用子域名结果替代本门禁。

- 验证成功：才可进入第 3 节。
- 返回 `DomainOwnerVerifyFail` 或任何其他失败：停止，检查 TXT 的主机名、区域、值和公共解析，完成本门禁前不得调用 `AddCdnDomain`。

**根域名归属 TXT 与后续 CDN CNAME 是两条用途不同、生命周期不同的记录。二者不可互相替代，也不能因为 TXT 已生效就跳过 CNAME。**

### 3. AddCdnDomain 创建加速域名

进入本节必须同时满足：根域名归属验证已通过、DNS 创建预检无未决冲突、目标 OSS Bucket 与 endpoint 已确认。以下模板适用于 OSS 静态站点：

```bash
aliyun cdn AddCdnDomain \
  --DomainName "${CDN_DOMAIN}" \
  --CdnType web \
  --Scope domestic \
  --Sources "[{\"content\":\"${OSS_ENDPOINT}\",\"type\":\"oss\",\"port\":80,\"priority\":\"20\",\"weight\":\"10\"}]" \
  --profile everything
```

参数审查要求：

- `--DomainName` 只能是 `${CDN_DOMAIN}`，不能误用参考域名或根域名。
- `--CdnType web` 与 `--Scope domestic` 是本静态站点国内加速模板；目标场景变化时必须重新评估。
- `Sources` 中的 `content` 必须来自目标 `${OSS_ENDPOINT}`，`type` 为 `oss`，端口为 `80`，`priority` 与 `weight` 分别为字符串 `"20"` 和 `"10"`。
- 源站地址、Bucket 和未来回源 Host 都必须属于目标站点，不能因为参考域名可用就照搬。

创建请求成功通常只返回 `RequestId`，**不会同时返回可立即使用的 CNAME**。`RequestId` 只是请求追踪信息，不是配置验收结果。继续轮询目标域名详情：

```bash
aliyun cdn DescribeCdnDomainDetail --DomainName "${CDN_DOMAIN}" --profile everything
```

创建初期可能同时出现 `Cname` 为空和 `DomainStatus=configuring`。必须等待返回非空 `Cname`，再将其作为 `${CNAME_TARGET}`；最终上线验收还要求 `DomainStatus=online`。如果创建失败、状态异常、源站不正确或长时间没有 CNAME，应停止并排查，不得继续 CNAME 或批量优化配置。

### 4. CNAME 配置与解析检查

只有第 3 节已经返回目标域名自己的非空 `${CNAME_TARGET}` 后，才能配置解析。写入前再次确认 `${RR}` 没有未解决的冲突记录；已有记录不能盲目覆盖。

在根区域添加目标 CNAME：

```bash
aliyun alidns AddDomainRecord --DomainName "${ROOT_DOMAIN}" --RR "${RR}" --Type CNAME --Value "${CNAME_TARGET}" --TTL 600 --Line default --profile everything
```

该命令必须同时满足：`DomainName` 是 `${ROOT_DOMAIN}`，`RR` 是目标主机记录，`Type` 是 `CNAME`，`Value` 是第 3 节返回的 `${CNAME_TARGET}`，TTL 为 `600`，线路为 `default`。

通过 DNS API 回读记录，在完整返回列表中核对 RR、类型、值、TTL 和线路；分页场景仍需检查所有相关页面：

```bash
aliyun alidns DescribeDomainRecords --DomainName "${ROOT_DOMAIN}" --PageNumber 1 --PageSize 100 --profile everything
```

再检查公共解析：

```bash
dig @223.5.5.5 +short CNAME ${CDN_DOMAIN}
```

公共结果应指向 `${CNAME_TARGET}`；比较时可规范化末尾根点，但不能接受指向参考域名或其他 CNAME 的结果。DNS 缓存可能导致不同解析器短时间返回不同结果，应等待并重查，而不是通过新增冲突记录“修复”。

**CNAME 生效只证明解析链路已接通，不等于 OSS 回源正确、私有对象可访问、HTTPS 已完成或优化项已经生效。**

### 5. 参考域名配置盘点与筛选

参考域名只能提供候选经验，不能直接提供目标写入负载。分别对参考域名和目标域名做只读盘点。`DescribeCdnDomainConfigs` 不增加功能名筛选，以取得完整配置视图：

```bash
aliyun cdn DescribeCdnDomainDetail --DomainName "${REFERENCE_CDN_DOMAIN}" --profile everything
```

```bash
aliyun cdn DescribeCdnDomainConfigs --DomainName "${REFERENCE_CDN_DOMAIN}" --profile everything
```

```bash
aliyun cdn DescribeDomainCertificateInfo --DomainName "${REFERENCE_CDN_DOMAIN}" --profile everything
```

```bash
aliyun cdn DescribeCdnDomainDetail --DomainName "${CDN_DOMAIN}" --profile everything
```

```bash
aliyun cdn DescribeCdnDomainConfigs --DomainName "${CDN_DOMAIN}" --profile everything
```

```bash
aliyun cdn DescribeDomainCertificateInfo --DomainName "${CDN_DOMAIN}" --profile everything
```

盘点响应可能含真实域名、账号或证书元数据，只能在受控环境内分析，不得粘贴回仓库。逐项建立下表，不允许只凭功能名决定复制：

| 功能项 | 参考当前值 | 是否域名／源站相关 | 分类 | 是否复制及理由 |
| --- | --- | --- | --- | --- |
| 逐项填写 | 记录参数而非整份响应 | 是／否 | 可按白名单复制／必须改为目标值／排除 | 写明目标适配依据与风险 |

三类处置标准：

- **可按白名单复制**：功能语义与目标一致，参数不含参考资源身份，并已完成目标兼容性审查。
- **必须改为目标值**：功能确有需要，但域名、源站、路径或其他值必须以目标资源重新构造并证明适用。
- **排除**：目标不需要、语义不明、涉及参考资源身份，或属于证书及强制 HTTPS 等独立门禁。

**禁止整份复制参考域名配置；只复制经过审查的白名单功能项。** 不得把 `Describe` 响应原样拼回 `BatchSet` 请求。尤其不得复制来源不明的 `ConfigId`、`ParentId`、DomainName、域名列表、CNAME、源站地址、回源 Host、证书、私钥、证书名、强制 HTTPS、强制跳转，以及参考域名专有的访问控制值。即使某项看似通用，也必须先证明它适用于目标。

**非证书参考白名单候选清单**

下表是已验证参考形态的候选审查清单，不是无条件通用预设。目标不需要或无法验证的项目必须排除；实际写入仍须按第 6 节小批量构造并回读。

| 候选功能 | 参考值／候选参数 | 复制前必须审查的事项 |
| --- | --- | --- |
| `brotli` | `enable=on` | 与目标压缩策略不冲突，并对实际文本资源做内容校验 |
| `gzip` | `enable=on` | 与 Brotli 及源站压缩行为共同验证，不能只看请求成功 |
| `tesla` | `enable=on`，`trim_js=on`，`trim_css=on` | 目标确实需要 JS／CSS 优化，并完成页面回归 |
| `set_hashkey_args` | `disable=on`，`keep_oss_args=on` | 缓存 hashkey 忽略 URL 参数、回源保留全部参数是否符合目标语义 |
| `range` | `enable=off` | 关闭 Range 回源是否适用于目标静态资源 |
| `host_redirect` 规则 1 | `regex=^/$`，`replacement=/index.html`，`flag=break`，`sequence=1` | 仅用于目录式静态页面；确认规则顺序和根路径行为符合目标 |
| `host_redirect` 规则 2 | `regex=^/([^.?#]+)$`，`replacement=/$1/index.html`，`flag=break`，`sequence=2` | 确认不会错误改写真实文件、查询串或带扩展名路径 |
| `path_based_ttl_set` | `path=/`，`ttl=2592000`，`weight=99`，`swift_origin_cache_high=off`，`swift_no_cache_low=off`，`swift_follow_cachetime=off`，`force_revalidate=off` | 30 天缓存是否适用于全部目标内容，以及发布刷新流程是否就绪 |

两个必须显式理解的副作用：

1. `set_hashkey_args` 的上述组合会忽略 URL 参数参与缓存 hashkey，同时在回源时保留参数。因此 `?v=...` **不再是可靠的缓存 busting 策略**，发布不能依赖修改查询参数来刷新缓存。
2. `path_based_ttl_set` 的 `/` 与 30 天 TTL 也会缓存 HTML。发布后可能需要主动刷新 CDN，否则旧 HTML 仍可能被访问；不能把源站文件已更新当作边缘缓存已更新。

`l2_oss_key` 不属于可盲目套用的通用优化项，只在第 7 节按目标私有 OSS 场景独立处理。证书、HTTP/2、OCSP、HSTS、强制 HTTPS 与强制跳转均不在本白名单内。

### 6. BatchSetCdnDomainConfig 应用目标配置

批量写入接口的准确名称是 `BatchSetCdnDomainConfig`（`Config` 为单数）。负载必须根据第 5 节审查结果重新构造，`DomainNames` 只能是 `${CDN_DOMAIN}`。请求 JSON 使用 `functionName`、`functionArgs`、`argName`、`argValue` 这些 lower camel 键。

下面仅演示第一批压缩功能，不表示其他候选项可以未经审查自动追加：

```bash
aliyun cdn BatchSetCdnDomainConfig \
  --DomainNames "${CDN_DOMAIN}" \
  --Functions "[{\"functionName\":\"brotli\",\"functionArgs\":[{\"argName\":\"enable\",\"argValue\":\"on\"}]},{\"functionName\":\"gzip\",\"functionArgs\":[{\"argName\":\"enable\",\"argValue\":\"on\"}]}]" \
  --profile everything
```

写入规则：

- 只包含第 5 节允许复制的功能；需要重写的项目使用目标域名、目标源站或目标路径自己的值。
- 新增条目不携带 `ConfigId`。更新既有条目时，只能使用**目标域名自己回读到的 ConfigId**，绝不能使用参考域名的 `ConfigId` 或 `ParentId`。
- 单次请求的域名数量乘以功能数量不得超过 20。仍应采用小批次写入，以便失败时定位具体功能。
- 请求中省略某个功能并不是删除机制，不得用“不写它”推断线上已删除或禁用。
- 某批失败时只针对该批排查，不扩大为整份参考配置重放，也不以多次重复请求代替原因分析。

每批写入后都必须完整回读目标配置：

```bash
aliyun cdn DescribeCdnDomainConfigs --DomainName "${CDN_DOMAIN}" --profile everything
```

将回读结果与“目标现有合理配置 + 本批预期白名单变更”逐项 diff：

1. 预期功能是否全部存在，参数值是否准确。
2. 是否出现预期之外的额外功能或参数。
3. 是否仍有参考域名、参考源站、参考 ConfigId 或其他参考专有值。
4. 未纳入本批的既有目标配置是否被意外改变。

发现额外、缺失或参考值残留时立即停止后续批次并修正。**命令返回 RequestId 或退出码成功，不能替代目标配置回读和差异核对。**

### 7. 私有 OSS 回源授权

CDN 的 `Sources.content` 对应 `${OSS_ENDPOINT}`，该 endpoint 必须与目标 `${OSS_BUCKET}` 的实际区域和资源归属一致。授权前先回读目标域名详情，确认没有把请求导向参考 Bucket 或其他源站。

**Bucket 必须保持私有，不得为了 CDN 回源改为公共读。** 同账号场景使用 `l2_oss_key` 开启 CDN 私有 OSS 回源认证，写入时只设置可写参数 `private_oss_auth=on`，从而仅开放回源所需能力：

```bash
aliyun cdn BatchSetCdnDomainConfig \
  --DomainNames "${CDN_DOMAIN}" \
  --Functions "[{\"functionName\":\"l2_oss_key\",\"functionArgs\":[{\"argName\":\"private_oss_auth\",\"argValue\":\"on\"}]}]" \
  --profile everything
```

如果目标已经存在该功能，应按第 6 节规则使用目标自己的 ConfigId 更新，不重复新增。回读时平台可能自动展示 `aliyun_id` 和 `private_oss_ram_unauthorized=off`；这些是自动附带、只读或不支持写入的字段，**不要把它们反向写入请求**。尝试写入不支持的 `private_oss_ram_unauthorized` 可能触发 `InvalidArgName.ValueNotSupported`，此时应移除该字段，而不是继续尝试其他未经证实的参数。

跨账号 OSS 授权不在本 Runbook 范围内，不得在本文件或命令中记录跨账号凭证；如确有该场景，应另行设计并评审最小权限方案。所有阿里云 CLI 认证仍只通过 `--profile everything`。

授权后必须同时验证三项，而不是只看接口成功：

1. 回读 `${CDN_DOMAIN}` 的完整配置，确认 `l2_oss_key.private_oss_auth=on`，且源站仍指向目标 `${OSS_BUCKET}`／`${OSS_ENDPOINT}`。
2. 通过 OSS 控制台或既有只读审计确认 Bucket ACL 仍为私有，没有为排障改成公共读。
3. 选择一个确实存在的无敏感测试对象，通过 CDN 请求它；对象路径错误导致的 404 不能误判为授权问题：

```bash
curl -I "http://${CDN_DOMAIN}/${OBJECT_PATH}"
```

若响应为 HTTP 403，且错误包含 `AccessDenied` 与 `bucket acl`，应检查上述私有回源认证是否正确生效。正确配置后，同一有效对象 URL 应返回 HTTP 200。若仍为 403，停止并继续排查授权、源站与对象权限，**不得以公共读作为修复手段**。

### 8. 验证与 HTTPS 及证书例外

最终验收严格按以下顺序执行，并分别记录证据。前一门失败时，不用后一门的结果掩盖问题。

**第一步：域名状态与 DNS**

```bash
aliyun cdn DescribeCdnDomainDetail --DomainName "${CDN_DOMAIN}" --profile everything
```

```bash
dig @223.5.5.5 +short CNAME ${CDN_DOMAIN}
```

预期：`DomainStatus=online`，公共 CNAME 指向目标自己的 `${CNAME_TARGET}`，详情中的源站也是目标 OSS。`configuring`、空 CNAME 或错误源站均不能通过验收。

**第二步：目标配置完整回读**

```bash
aliyun cdn DescribeCdnDomainConfigs --DomainName "${CDN_DOMAIN}" --profile everything
```

预期：目标配置与审查后的白名单及目标重写值逐项一致，私有 OSS 授权符合第 7 节，无参考域名专有值，无未经批准的证书或强制跳转配置。遗漏功能和额外功能都必须解释并修正。

**第三步：私有 OSS 回源**

```bash
curl -I "http://${CDN_DOMAIN}/${OBJECT_PATH}"
```

预期：有效测试对象经 CDN 返回 HTTP 200，同时 Bucket 仍为私有。只有 CDN 配置正确而对象 403，或把 Bucket 改成公共读后得到 200，都不算通过。

**第四步：业务 URL 与缓存行为**

```bash
curl -I "${BUSINESS_URL}"
```

检查业务状态码、内容类型、重定向路径、静态资源可用性和缓存响应头。重复请求后可能出现 `X-Cache: HIT` 和 `X-Swift-CacheTime: 2592000`，它们可作为命中与 TTL 的辅助证据，但**不是每个响应都保证出现**；首次请求、不同缓存键、不可缓存响应或其他节点可能表现不同。不能只因缺少某个头就判失败，也不能只凭出现 `HIT` 就判定全部业务正确。

请始终区分三层结果：

- **命令成功**：API 已受理并返回 RequestId 或正常退出。
- **配置成功**：目标资源回读与预期完全一致。
- **业务可用**：真实 URL、私有回源、页面资源和缓存行为均通过验证。

这三层必须分别成立，不能相互替代。

**HTTPS 与证书是批量复制的明确例外**

**证书与私钥不从参考域名复制，目标域名证书单独申请、上传与绑定。** 证书和私钥不得写入 `AGENTS.md`，证书名、证书 ID 及绑定关系也必须按目标重新审查。参考域名已有 HTTPS 或证书，不代表其证书覆盖 `${CDN_DOMAIN}`；除非证书 SAN／通配范围实际覆盖目标，否则不得复用。即使覆盖，也应在独立证书清单中确认有效期、区域和归属后再绑定，而不是复制参考响应。

- 目标证书尚未就绪：跳过 HTTPS、HTTP/2、OCSP、HSTS、强制 HTTPS 和 HTTP→HTTPS 强制跳转，并将这些项目明确报告为“待证书就绪后配置”。不得宣称与参考域名已完全对齐。
- 仅看到 TLS 1.3 为开启状态，不能证明 HTTPS 证书已经配置或可用。
- HTTP 连通性预检只能记为 HTTP 预检通过，不得表述为 HTTPS 验证完成。
- 未完成 HTTPS 实测前，不得开启 HSTS 或强制跳转，避免把用户导向不可用的 HTTPS。

目标证书已经独立申请并确认可用后，可使用证书服务中的目标证书 ID 进行绑定。以下示例适用于证书服务库存证书，其他证书来源需重新审查参数，且不得在命令示例或文档中填入私钥：

```bash
aliyun cdn SetCdnDomainSSLCertificate \
  --DomainName "${CDN_DOMAIN}" \
  --SSLProtocol on \
  --CertType cas \
  --CertId "${CERT_ID}" \
  --CertRegion "${CERT_REGION}" \
  --profile everything
```

绑定后回读目标证书信息，并单独验证 HTTPS 业务 URL：

```bash
aliyun cdn DescribeDomainCertificateInfo --DomainName "${CDN_DOMAIN}" --profile everything
```

只有证书覆盖范围、有效期、目标绑定和 HTTPS 实际访问均通过后，才可独立评估 HTTP/2、OCSP、HSTS 与 HTTP→HTTPS 跳转。它们不得借助第 5 节参考白名单批量照搬，也不得把证书绑定请求成功直接记为 HTTPS 业务验收完成。
