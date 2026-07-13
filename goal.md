# VertoAD 完整产品与技术方案

## 1. 产品定位

VertoAD 是一个三端完整的广告联盟/广告投放平台，固定品牌为 VertoAD，不做白标。平台面向：

- **管理员**：运营广告平台、审核广告、管理用户/组织、配置系统、处理财务、查看风控和错误日志。
- **广告主**：创建组织、充值点数、制作素材、创建活动、配置定向/预算、查看报表、使用开放 API。
- **站长/流量主**：创建组织、验证站点、创建广告位、接入 JS SDK、查看收益、申请提现、处理客服工单。

核心商业闭环：

1. 广告主用充值密钥兑换平台点数。
2. 广告主创建广告活动和素材。
3. AI 预审广告素材、文案和落地页，人工终审。
4. 站长验证站点后创建广告位并接入 JS SDK。
5. 平台通过 JS SDK + sandbox iframe 投放广告。
6. 有效展示/点击实时扣广告主点数，并按分成给站长记收益点数。
7. 后台提供报表、归因、风控、提现、审计和客服能力。

点数规则：

- **100 点 = 1 元人民币口径**。
- 广告主余额、活动预算、扣费、站长收益都用点数记账。
- 站长提现时按点数折算人民币，由管理员人工打款。

## 2. 技术架构

整体架构：

- **父仓库 + 两个 Git submodule**
  - 父仓库：文档、部署说明、环境编排。
  - `frontend` submodule：React SPA、广告 SDK、开发者文档。
  - `backend` submodule：Slim 4 API、OAuth2、投放、账务、后台任务。
- **前端**
  - React + Vite + pnpm workspace。
  - shadcn/ui，视觉风格为 Modern SaaS Ad Console。
  - ECharts 做报表、大屏、趋势、地域、漏斗和热力图。
  - Cloudflare Pages 托管，按分支自动部署。
- **后端**
  - PHP 8.4.22 + Slim 4。
- staging/prod 后端使用 Debian 12 + 宝塔面板管理的 Apache 2.4 与 PHP-FPM；Apache 只服务 `backend/public`，代码目录通过 Git remote 拉取目标分支。
  - Doctrine DBAL + Repository。
  - Phinx 管理数据库迁移。
  - Composer 提交 `composer.lock`，服务器用 `composer install --no-dev`。
  - IP geo 不在投放请求链路同步调用第三方服务；后端提供异步 provider registry、中间层队列、Cron 解析任务和 canonical geo store。
  - IP geo canonical store 和 lookup queue 默认持久化到 MySQL；Redis 不再是 IP geo 队列唯一依赖，只在显式 `IP_GEO_REPOSITORY=redis` 时作为可选适配器使用。
  - IP geo provider registry 必须支持默认免费 provider、provider 权重/故障切换、字段转换 mapping、默认国家码和 provider 级超时；provider API key 等敏感值只通过部署 secret 引用。
- **数据库与缓存**
  - MySQL 8。
  - Redis 8.8.0 独立云应用，镜像 `index.docker.io/library/redis:8.8.0`，共享 IP 独立端口，仅强密码。
  - Redis 用于投放缓存、频控、限流、事件缓冲、任务锁。
  - staging/prod 部署配置必须使用至少 32 字符的随机 Redis 密码，声明已禁用 `FLUSHALL`、`FLUSHDB`、`CONFIG` 并启用认证失败告警；发布前运行 `composer run redis:readiness -- --env-file=<path>`，以真实认证读写/TTL 回路、Redis 版本和非破坏性 `ACL DRYRUN` 结果作为验收证据，不能只信任环境变量库存声明。
- **对象存储**
  - 使用 AWS S3 SDK 的 S3-compatible 抽象。
  - 初始配置指向 Cloudflare R2，后续可迁移其他 S3 兼容服务。
  - 素材上传采用后端签名直传，后端确认后落库。
  - 财务付款凭证使用独立、非公开的 `WITHDRAWAL_PROOF_S3_*` bucket，不得与公开素材 bucket 或 `BACKUP_S3_*` 备份目标重合；staging/prod 强制 HTTPS 和 SSE，`WITHDRAWAL_PROOF_S3_MAX_INSPECT_BYTES` 必须与 API/数据库的 10 MiB 上限一致。确认接口只接收 `proof_id`，后端通过私有 S3 API 校验对象 key、MIME、大小、魔数和实际 SSE 元数据并计算权威 SHA-256，不能信任客户端提交的对象元数据或 checksum。
  - Cloudflare R2 官方支持 `aws-sdk-php` 和 presigned URL：<https://developers.cloudflare.com/r2/examples/aws/aws-sdk-php/>
  - R2 的 S3 API 不实现 AWS SSE-S3 头，但 R2 会自动以 AES-256-GCM 加密所有对象；使用 `R2-AES256` 时只允许 HTTPS account endpoint，并将官方 provider-managed encryption 作为 readiness evidence。AWS/MinIO 等其他 provider 继续使用 `AES256`/`aws:kms` 并校验实际 SSE 元数据。
- **网络**
  - 前端、API、广告投放、SDK、素材访问都走 Cloudflare 代理。
  - 后端通过 Cloudflare 真实 IP 头解析访客 IP，参考 `CF-Connecting-IP`：<https://developers.cloudflare.com/fundamentals/reference/http-headers/>
  - 解析后的真实 IP 先按哈希查询 canonical geo store；未命中时仅入队 IP geo 解析任务，serve/track/click/risk 请求不等待 provider 返回。

域名规划：

- `app.vertoad.example`：广告主/站长/管理员统一 SPA。
- `api.vertoad.example`：REST API 和 OAuth2。
- `ads.vertoad.example`：广告 iframe、serve、click redirect、track。
- `sdk.vertoad.example`：托管 JS SDK。
- `assets.vertoad.example`：素材/CDN 访问。
- `docs.vertoad.example`：开发者文档。

环境：

- `staging` 对应 `dev` 分支。
- `prod` 对应 `main` 分支。
- 本地修改推送到 `dev`，staging 服务器拉取 `dev`。
- staging 到 prod 必须开 PR，合并后 prod 服务器拉取 `main`。
- staging/prod 的数据库、R2 bucket、OAuth 回调、Cloudflare 配置、系统配置全部隔离。

## 3. 核心功能模块

### 管理员后台

一级模块：

- 总览大屏。
- 用户与组织管理。
- RBAC 权限管理。
- 广告审核。
- 活动、素材、广告位管理。
- 点数账本、充值密钥、提现管理。
- 报表分析。
- AI 审核配置。
- 机器学习风控。
- 功能灰度平台。
- 业务配置中心。
- 客服工单。
- 审计日志。
- PHP/API 错误日志和运维大屏。
- request_id 关联查询、管理员日志页面实时 IP geo 查询、跨审计/错误/系统/投放/风控日志的关联查询，以及 IP geo 队列/解析状态。
- 备份恢复。

系统配置：

- `.env` 只放数据库连接、应用主密钥、基础连接信息。
- 业务配置全部后台化，包括：
  - 广告类型。
  - 违规词。
  - 分成比例。
  - 计费参数。
  - Cloudflare Turnstile。
  - OpenAI-compatible AI 审核配置。
  - IP geo provider registry/中间层策略，当前后端配置键为 `serving.geo_provider`；包含 `enabled`、`include_builtins`、`providers[]`、`batch_size`、`max_attempts`、`retry_backoff_seconds`、`cache_ttl_seconds`、`queue_source` 和 `default_country_code`。provider 使用稳定 `id`、HTTPS `endpoint_template`、`fields` 字段映射、`regions`、`weight`、`timeout_seconds`、可选 `api_key_env_var` 和 `headers`；provider API key 等敏感值只通过部署 secret 引用。
  - 通知 Webhook。
  - 功能开关。
- 配置版本化、可回滚、全量审计。

### 广告主端

能力：

- 组织与成员管理。
- 点数余额、充值密钥兑换、消费记录。
- 活动管理。
- 素材库。
- Fabric.js 广告设计器。
- 平台模板和组织私有模板。
- 定向、预算、排期、出价。
- AI 审核状态和人工审核结果。
- 报表、ROI、归因。
- OAuth/API client 自助创建。
- Webhook 配置。
- 通知、审计、客服工单。

### 站长端

能力：

- 组织与成员管理。
- 站点创建与域名所有权验证。
- 站点验证方式支持 HTML meta、DNS TXT、验证文件。
- 站点验证通过后，广告位可免管理员审核创建。
- 广告位支持预设尺寸 + 自定义尺寸 + 响应式规则。
- SDK 接入代码生成。
- 收益报表。
- 提现申请。
- 通知、审计、客服工单。

### 客服系统

完整客服系统：

- 广告主/站长可提交工单。
- 工单可关联广告、活动、素材、站点、广告位、账务流水、审核记录。
- 支持状态流转、内部备注、附件、优先级、负责人。
- 管理员处理并保留审计记录。

## 4. 广告设计器与素材

设计器：

- Fabric.js。
- 支持图层、文本、图片、形状、滤镜、历史记录、撤销/重做、自动保存、模板、快捷键。
- 不做实时多人协作。
- 支持设计版本历史。
- 支持平台模板和组织模板。

当前已实现的 Creative Template / Design Version 契约：

- 后端持久化 `creative_templates`、`creative_designs`、`creative_design_versions`，其中平台模板 `organization_id = null`，组织模板带组织 ID，设计版本为 append-only，并用 `(design_id, version_number)` 保证版本号唯一。
- 后端提供 `/api/v1/creative/templates`、`/api/v1/creative/designs`、`/api/v1/creative/designs/{design_id}/versions`，全部使用统一 `{ data, error, meta, request_id }` envelope，并纳入 OpenAPI 3.1 契约测试。
- 模板权限分为 `creative.template.read.own`、`creative.template.write.own`、`creative.template.manage.platform`；设计权限分为 `creative.design.read.own`、`creative.design.write.own`。平台模板创建依赖平台模板管理权限，不再硬编码为仅超级管理员。
- `scope=all` 模板列表稳定返回平台模板优先、组织模板随后，同类内部按更新时间倒排；跨组织设计/版本访问返回 `404 not_found`，避免泄露资源存在性。
- 创建设计会在同一事务内写入设计和初始版本；追加版本会事务性递增 `current_version`，并写入 `creative.design.version_created` 审计事件。
- 前端 `createCreativeApi` 是模板/设计/版本的 typed client，校验后端 envelope、nullable 字段和异常 payload；OpenAPI contract test 会采样这些端点，防止路径、query、字段漂移。
- `CreativeDesignerPanel` 接入模板与版本工作流：右侧为 `Layers / Templates / Versions` tabs；模板列表展示平台/组织 badge、尺寸和 tags；应用模板调用 Fabric adapter `loadFromJson()` 并从 Fabric JSON 重建图层；保存版本在有会话和组织范围时调用后端，无会话/组织时显示本地化 guard，不发请求。
- 后端版本历史和本地自动保存历史在 UI 中分区展示。后端版本按版本号倒排并按 `version_id` 去重；本地自动保存使用独立 `local vN` 标签，避免和后端 `vN` 混淆。
- 所有新增 Creative Designer 可见字符串必须同时存在于 `zh-CN` 与 `en-US` 字典，并由 i18n parity/component tests 覆盖。

素材类型：

- 图片广告。
- 文字广告。
- Fabric 结构化广告。
- 视频广告。
- 不允许广告主上传任意 HTML/JS。

Fabric 投放方式：

- 素材保存为结构化 JSON + 资源引用。
- iframe 内用平台受控渲染器运行时渲染 JSON。
- 同时生成 PNG/WebP 快照，用于预览、审核、降级展示。

视频广告：

- 受限上传，不做服务端转码。
- 限制格式、大小、时长、分辨率。
- 支持 MP4/WebM。
- 统计开始、25%、50%、75%、完成、静音、暂停、点击。
- 计费仍只按 CPM/CPC。

当前已实现的视频播放 telemetry 契约：

- `/api/v1/ads/track` 支持默认 `event_type=impression` 的有效展示上报，也支持非计费视频播放事件 `video_start`、`video_25`、`video_50`、`video_75`、`video_complete`、`video_mute` 和 `video_pause`。
- Impression 上报仍必须包含 `visible_ratio` 与 `visible_ms`，并满足可见比例/停留时间阈值；视频播放事件不要求 viewability 字段。
- 视频播放事件按 `event_type + event_id` 幂等去重，保留 `request_id`、IP、UA、geo、广告/活动/站点/广告位上下文，进入 Redis/MySQL/raw_events/Cron/归档链路。
- 视频播放事件 `cost_points = 0`，`AdEventBillingService` 对所有非 `impression`/`click` serving event 返回 `non_billable_event`，Cron 消费后只标记 skipped，不扣广告主点数、不给站长入账。
- OpenAPI `AdTrackRequest` 已声明 `event_type` 枚举和视频事件契约；视频点击仍走平台 click redirect，并按 CPC 有效点击规则计费。

文件校验：

- 校验扩展名、MIME、文件魔数、大小、尺寸、视频时长。
- 异步生成缩略图和审核快照。

## 5. 广告投放与计费

投放接入：

- 站长使用托管 JS SDK 或 npm 包。
- 普通接入使用 `<script>` 托管脚本。
- 现代项目可安装 npm 包。
- SDK 配置包含 `site_id`、`slot_id`、自动尺寸、懒加载、事件回调、调试模式、降级占位。

展示形态：

- JS SDK 在站长页面创建 sandbox iframe。
- iframe 从 `ads` 域拉取广告。
- 严格 sandbox，只开放必要能力。
- 点击必须走平台 click redirect，再 302 到落地页。

访客识别：

- SDK 在站长一方域名下生成本地 `viewer_id`。
- 不依赖第三方 cookie。
- `viewer_id` 用于频控、归因、风控和报表。

广告选择：

- 质量加权竞价。
- 候选广告按广告位、定向、预算、排期、频控、出价、历史 CTR、质量分、风控状态综合排序。
- 活动、广告位、定向规则、预算快照缓存到 Redis。
- 审核、预算、配置变化时主动失效缓存。

定向：

- 地域、设备、时段、站点、广告位。
- 地域识别使用 IP geo 中间层，不由投放请求同步调用外部 HTTP provider。
- 业务配置维护 `serving.geo_provider` 作为异步 IP geo provider registry：registry 支持 `default_country_code` 作为 provider 数据缺失时的默认国家码；每个 provider 有稳定 `id`、HTTPS `endpoint_template`、`fields` 字段映射、`regions`、`weight`、`timeout_seconds`、可选 `api_key_env_var` 和 `headers`；provider API key 等敏感值只放部署 secret。
- 默认内置免费 provider 用于无密钥启动和本地/staging 验证，生产可通过 `include_builtins`、`providers[]`、`regions`/`weight` 和字段映射调整解析策略，不改投放代码。
- serve/track/click/risk 请求从 canonical geo store 读取 `canonical_geo_code`，例如 `CN-SH`；未命中或过期时只写入 IP geo lookup queue，由受保护 Cron job `ip-geo-resolve` 批量解析。
- canonical geo store 保存 IP 哈希、规范国家/省市字段、经纬度、时区、provider_id、resolved_at、raw_payload_hash 和 redacted `raw_payload_summary`。
- 当前后端已实现 MySQL 持久化 `ip_geo_records`、`ip_geo_lookup_tasks`、`ip_geo_lookup_request_ids`：`ip_geo_records` 保存 canonical geo、`canonical_geo_code`、provider 和 redacted raw payload 摘要；lookup tasks 保存 pending/processing/failed/dead/resolved 状态、重试退避、租约过期回收、`request_id` 和 request ID 关联索引。
- `IP_GEO_REPOSITORY` 支持 `database`、`redis`、`memory`；生产默认 `database`，local/testing 未显式配置时可内存回退以保持测试确定性。`serving.geo_provider.cache_ttl_seconds` 同时作为 DB canonical record freshness window 和 Redis record TTL。
- 首次投放允许 unknown geo：没有 `canonical_geo_code` 时不能因为 geo 未解析而阻塞响应；只能跳过需要明确地域命中的候选，仍可投放无地域限制或其他条件满足的广告。
- 管理员日志页面提供实时 IP geo 查询接口，用于排查，不作为投放路径依赖；接口只接收 `ip_address`，查询必须鉴权、审计，provider 选择和 canonical store 写入由后端策略决定。
- PHP/API 错误、审计、系统日志、webhook delivery、serve/track/click 事件、risk 判定和 IP geo lookup 任务都保留 `request_id`，运维接口支持按 `request_id`、actor、action、subject、IP、endpoint、entry_type 和时间范围做关联查询。
- 当前前端管理员日志页已接入 Operations request-correlation API：支持 request_id-only grouped drilldown、关联要素筛选、entry_type 日志族筛选、分页加载、表格/垂直时间轴切换，以及同页实时 IP geo 查询；所有可见字符串必须同时维护 `zh-CN` 与 `en-US` 字典并由 i18n/组件测试覆盖。
- 当前后端已实现 durable operation correlation logs：`operation_system_logs` 持久化 PHP/API 错误衍生的系统日志快照，`operation_risk_decision_logs` 持久化投放拒绝和无效点击等风控判定；Operations request-correlation API 可从 MySQL 返回 audit/error/system/serving/risk/IP geo 关联条目，并保留 legacy 派生回退以兼容内存测试场景。secondary system/risk log 写入为 best-effort，不能因为日志表或日志仓库短暂失败而改变错误捕获、广告投放或点击跳转主链路契约；click 风控日志使用当次 click 请求的 IP、UA、geo、endpoint 和 method，而不是复用 serve 时的上下文。
- `request_id` 必须在同一个 HTTP 请求内稳定传播；审计日志、错误日志和系统日志只能复用请求入口解析出的同一个 `request_id`，不得各自重新生成不同 ID。

预算：

- 总预算、日预算、小时预算。
- 余额实时扣点。
- 超过预算或余额不足自动暂停投放。

计费：

- 支持 CPM 和 CPC。
- 有效展示按 CPM 扣点。
- 有效点击按 CPC 扣点。
- CPA 不作为计费模式，但支持转化归因和 ROI 报表。

有效展示：

- iframe 进入视口，且可见比例和停留时间达到阈值才算有效展示。

有效点击：

- 点击经过 redirect 记录。
- 短时重复、异常频率、无展示前置、高风险风控点击不扣费或进入复核。

频控：

- 按活动 + 广告位 + viewer_id 做小时/天展示和点击频控。

当前已实现的 Serving Frequency Cap 契约：

- `campaign_serving_frequency_caps` 同时保存小时/天展示 cap 和小时/天点击 cap；`DatabaseAdCandidateRepository` 会把 `hourly_impression_cap`、`daily_impression_cap`、`hourly_click_cap`、`daily_click_cap` 水位一起注入投放候选。
- 频控 Redis key 以事件类型隔离，展示/serve 计数和点击计数不会互相污染；内存实现和 Redis 实现都按活动 + 广告位 + viewer_id + 小时/天窗口计数。
- 投放选择时同时检查展示 cap 和点击 cap；达到任一小时/天 cap 的候选会被跳过，所有候选都被频控拦截时返回 `frequency_cap_exceeded` no-fill。
- 有效点击通过 `AdServingService::recordClick()` 记录后才写入点击频控；缺少有效展示、重复点击窗口、unsafe landing、错误 viewer/decision 和重复事件 replay 不会增加点击频控计数。
- 点击 cap 的效果体现在后续 serve 选择中；click redirect 当次仍只沿用现有点击有效性校验和 302/422 契约，不引入新的同步第三方请求或额外 OpenAPI 响应形态。

落地页：

- 审核落地页协议、域名、黑名单、重定向和 AI 风险。
- 点击跳转统一经过平台中转。

## 6. 账务、密钥与提现

点数账本：

- 全平台使用点数。
- 100 点 = 1 元。
- 账本不可修改历史。
- 误扣、作弊回滚、人工调整都追加 reversal/adjustment 流水。
- 每条流水记录来源、原因、操作者、关联广告/活动/站点/事件。

充值密钥：

- 管理员生成指定点数的充值密钥。
- 支持批次。
- 密钥可再次查看。
- 明文密钥使用应用级主密钥加密存储。
- 同时保存 hash 用于兑换验证。
- 查看明文需要高权限，并写审计日志。

提现：

- 站长收益先记点数。
- 提现按固定比例折算人民币。
- 流程：站长申请 -> 管理员/财务审核 -> 人工打款 -> 标记完成并上传凭证/备注。
- 审核状态与付款状态独立；只有 `review_status=approved` 后才能上传付款凭证，标记 `payment_status=paid` 必须绑定同一提现、同一站长组织的 server-verified 凭证、付款人、非空备注和付款时间。
- 支持提现拒绝、撤销、重新申请。

站长分成：

- 全局默认比例。
- 可按站长、组织、广告位覆盖。
- 配置版本化并审计。

## 7. 数据分析、归因与冷数据

事件链路：

- track/serve/click 接口先写 Redis 缓冲。
- Cron API 触发批处理任务，把事件批量落 MySQL。
- MySQL 热事件表按时间分区。
- 原始事件永久保留。
- 热数据留 MySQL，旧数据归档到 S3-compatible。

归档：

- Parquet 格式。
- 按 event_type/date/hour 分区。
- 归档后聚合表永久保留。
- 后台支持直接跨库查询：通过 DuckDB 异步任务读取对象存储 Parquet，生成查询结果。

报表：

- 展示、点击、CTR、消费、收益。
- 地域、省市、设备、浏览器、分辨率、时段。
- 活动、广告、广告位、站点、组织维度。
- 视频播放漏斗。
- 广告 iframe 内互动热力图。
- 风控分、无效流量、异常 CTR。
- 收入趋势、客户价值、广告位 ROI。

转化归因：

- 支持浏览器转化像素和 Server API。
- 默认末次点击归因。
- 归因窗口可按组织/活动配置。
- 归因只用于 ROI、CVR、转化路径分析，不用于扣费。

数据留存：

- 原始事件永久保留。
- MySQL 热分区定期归档到对象存储。
- 聚合数据永久保留在 MySQL。
- 冷数据通过 DuckDB 查询任务访问。

隐私合规：

- 中外合规预留。
- 支持隐私政策、数据导出、删除请求、同意记录能力。
- 因选择“日志原样记录”，完整敏感日志只允许超级管理员查看。

## 8. 安全、认证与开放平台

认证：

- 完整 OAuth2 平台。
- 使用 `league/oauth2-server`。
- 一方 SPA 使用 Authorization Code + PKCE。
- 第三方服务端支持 Client Credentials 和 Authorization Code。
- Access token 短有效期。
- Refresh token 轮换并可撤销。
- API 路径版本：`/api/v1/...`。
- API 响应统一 `{ data, error, meta, request_id }` envelope。
- OpenAPI 3.1 优先维护契约。

开放 API：

- 首批开放广告管理和报表。
- 广告主组织可自助创建 OAuth client/API key。
- 站长侧暂不开放写 API。
- 提供完整开发者文档：SDK、OAuth、广告主 API、转化回传、Webhooks、错误码、示例代码。

Webhooks：

- 审核结果。
- 点数变动。
- 活动状态。
- 转化接收。
- 提现状态。
- API client 变更。
- Webhook 要有签名、重试、失败日志。

人机验证：

- 不做自研 PoW。
- 使用 Cloudflare Turnstile。
- 作用于高风险入口：登录、注册、找回密码、OAuth 授权确认、密钥兑换、异常点击/提交。

权限：

- RBAC + 细粒度权限码。
- 组织内权限和管理员后台权限复用权限模型。
- 全敏感操作审计。
- 用户 MFA 可选，不强制。

限流：

- Cloudflare WAF/限流 + 应用 Redis 限流。
- 应用层按 IP、用户、OAuth client、组织、端点限流。

日志：

- 敏感操作审计日志。
- PHP/API 错误自动捕获入库。
- 错误日志进入运维大屏。
- 完整错误上下文仅超级管理员可见。

## 9. AI 审核、风控与灰度

AI 审核：

- OpenAI-compatible API，可配置 base_url、key、模型、提示词。
- 使用官方兼容格式 SDK/API。
- 审核输入包含素材快照、视频快照、Fabric 文本、广告文案、落地页 URL 和抓取摘要。
- 输出风险标签、风险分、建议、理由。
- 状态机按职责分离：Campaign 投放状态只保存 `draft`、`active`、`paused`、`archived`；Review 审核状态保存 `draft/pending_ai/ai_reviewing/needs_human/approved/rejected` 和人工 `final_decision`。
- 前端和 OpenAPI 契约不得把 `ai_reviewing`、`needs_human`、`approved`、`rejected` 写入 Campaign status；广告主提交审核先保存 Campaign draft，再调用 Review API，人工通过后再由广告主显式 PATCH Campaign `active`，活动投放中可 PATCH `paused`。
- AI 预审，人工终审。
- 当前数据库和测试契约已在 Campaign API、OpenAPI 和 `campaigns.status` 数据层约束中钉住 Campaign status 只能为 `draft/active/paused/archived`，review-only 状态不能写入 Campaign。

机器学习风控：

- 离线训练 + 在线规则评分。
- 请求链路不实时调用模型。
- 批处理生成风险特征、阈值和轻量评分结果。
- 在线服务查 Redis/MySQL 风控分和规则。
- 高风险事件不扣费或进入复核。

风控特征：

- IP、UA、viewer_id。
- 重复点击。
- 点击前是否有有效展示。
- 频率异常。
- 来源域名异常。
- 广告位异常 CTR。
- 地域/设备异常。
- 视频/互动异常。
- 转化异常。

灰度平台：

- 支持环境、组织、用户、角色、百分比、时间窗口。
- 额外支持站点和广告位维度。
- 用于广告类型、AI 审核、开放 API、投放策略、SDK 能力和实验功能。

## 10. 后台任务、部署与运维

后台任务：

- 不使用系统级计划任务。
- 暴露受保护 Cron API。
- 外部定时器用 GET 请求调用。
- 鉴权：固定密钥 + IP 白名单。
- 每个任务有 Redis 分布式锁，避免并发。
- 任务包括：
  - Redis 事件消费。
  - IP geo lookup 队列解析和 canonical store 刷新。
  - 聚合统计。
  - Parquet 归档。
  - DuckDB 冷数据查询。
  - AI 审核队列。
  - 风控特征计算和离线训练。
  - 过期 token 清理。
  - 配置缓存刷新。
  - 备份检查。
  - Webhook 重试。

初始化：

- 全新环境通过受保护的 `/install` 网页初始化；远程安装强制 HTTPS、同源 CSRF 和至少 32 字符的高熵 `INSTALL_TOKEN`，本机 loopback 可免远程 token。
- `VERTOAD_ENV_FILE` 指向 Git checkout 外的绝对 secret 文件；API、Phinx 和 installer 必须读取同一文件，installer 成功时原子回写生成的应用/OAuth/Cron/Webhook 密钥并清空 `INSTALL_TOKEN`。
- installer 同时执行 Phinx migration，写入第一个超级管理员、基础角色、权限码、默认业务配置、无 client secret 的一方 SPA public OAuth 初始 client（Authorization Code + S256 PKCE + refresh rotation）、系统配置版本，并创建 `storage/install.lock` 永久禁用安装入口。
- 首次安装前使用部署校验器的 `-InstallerBootstrap` 模式验证 `APP_ENV` 和强安装 token；安装完成并补齐 Redis、S3、Turnstile 等运行配置后，必须通过完整 staging/prod 严格校验和健康检查。

备份恢复：

- MySQL 备份。
- 对象存储关键对象和元数据备份。
- 业务配置版本备份。
- staging 定期演练恢复。
- 备份和恢复操作写审计日志。
- 当前后端已实现持久化 `operation_backup_jobs`、乐观并发 claim、同一源备份仅一个 active restore、受保护的 `backup-create`/`backup-restore` Cron job，以及查询、创建、详情、staging-only 恢复四个 Operations API；所有接口使用统一 envelope、细粒度平台权限并纳入 OpenAPI 3.1 契约。
- MySQL 备份 runner 通过参数数组直接启动 `mysqldump`/`mysql`，不经过 shell，密码只通过子进程 `MYSQL_PWD` 注入；恢复环境在 API 和 executor 双重校验，生产环境默认并必须禁用恢复。
- 关键对象通过稳定 source registry 管理：`assets` 和 `archive` 读取主 `S3_*` 存储，`withdrawal_proofs` 读取独立私有 `WITHDRAWAL_PROOF_S3_*` 存储；只备份 creative、`verified` payment proof 和 `completed` Parquet 分区。备份目标使用独立 `BACKUP_S3_*` S3-compatible/MinIO 配置，不得与任一 source endpoint + bucket 重合；staging/prod 强制 HTTPS，目标对象使用 `AES256`/`aws:kms` 的实际 provider SSE 元数据，或使用 Cloudflare R2 的 `R2-AES256` provider-managed at-rest evidence。
- source 与 BACKUP target 可以跨 endpoint/provider；executor 禁止依赖 S3 `CopyObject`，必须经 `BACKUP_TEMP_DIR` 的 job-scoped 临时文件下载、校验、上传并在成功或失败后清理，恢复时按原 source 和 MIME 写回。
- 数据库保存可信 `manifest_sha256`；manifest 使用 `vertoad-backup-manifest-v2`，每个对象固定记录 `source_storage`、`source_key`、`target_key`、`content_type`、`bytes`、`sha256`。恢复前严格校验 schema/identity、可信 job metadata、source/target key 唯一性、MIME 格式、总字节数及实际对象/临时文件的精确 bytes + SHA-256，恢复写回后再次校验；同大小 manifest 或对象篡改必须拒绝。
- 恢复完成后写入 `vertoad-restore-evidence-v1` evidence，保留源备份、可信 manifest 哈希、MySQL 哈希、恢复对象数、操作者、原因和完成时间；Operations summary 从持久化 job 动态派生最近备份与演练证据。每次 staging 演练必须留存真实 source/target endpoint 的 job、manifest、provider SSE 或 R2 managed AES-256 evidence、逐 source 恢复校验及应用 smoke evidence；内存测试不能替代 hosted MinIO/S3-compatible/R2 rehearsal，未实际执行并留证时不得声称完成。

部署：

- 前端 Cloudflare Pages 按分支自动部署。
- 后端 staging/prod 服务器按分支拉取代码。
- 后端部署流程：
  - 拉取目标分支。
  - `composer install --no-dev`。
  - 执行 Phinx 迁移。
  - 刷新配置/路由/投放缓存。
  - 运行健康检查。
- 生产部署必须从 PR 合并到 `main` 后执行。

## 11. 测试与验收

测试策略：全面测试金字塔。

后端：

- 单元测试：Repository、Service、账本、风控规则、预算计算、OAuth token。
- 集成测试：MySQL、Redis、S3-compatible、Turnstile mock、AI provider mock。
- API 契约测试：OpenAPI 与实际响应一致。
- 安全测试：鉴权、权限、限流、CSRF/CORS、OAuth PKCE、refresh token 轮换。
- 账务测试：扣点、分成、冲正、提现、密钥兑换并发。
- 投放测试：候选广告、频控、预算停止、缓存失效。
- Cron 测试：锁、重试、失败记录、幂等。

前端：

- 组件测试：表格、表单、设计器基础操作、权限控制。
- E2E：登录、创建活动、上传素材、提交审核、站点验证、创建广告位、SDK 接入、提现申请。
- 可视化检查：Modern SaaS Ad Console 风格一致，移动端不重叠。
- SDK 测试：托管脚本、npm 包、懒加载、iframe、事件回调、降级占位。

性能与稳定性：

- serve/track/click 高并发压测。
- Redis 队列积压测试。
- MySQL 分区查询测试。
- DuckDB 冷归档查询测试。
- Cloudflare 代理真实 IP 测试。
- 对象存储 presigned upload 测试。

验收场景：

- 广告主充值密钥兑换点数后创建图片广告，AI 预审，人工通过，站长广告位展示并扣 CPM。
- 同一广告点击经过 redirect，风控判定有效后扣 CPC，报表出现点击和 CTR。
- 站长收益按分成入账，并可申请提现。
- 广告主安装转化像素，点击后发生转化，ROI 报表归因为末次点击。
- Redis 事件堆积后 Cron API 批量落库，聚合报表正确。
- 热数据归档为 Parquet 后，后台 DuckDB 查询任务能读取冷数据。
- PHP API 抛错后错误日志入库，超级管理员可在大屏查看完整上下文。

## 12. 明确假设与风险

默认假设：

- PHP 8.4.22 + Apache 2.4 + MySQL 8 在 Debian 12/宝塔部署环境中由部署配置保证可运行。
- Redis 公网端口只使用强密码，不启用 IP 白名单或 TLS；这是高风险选择，方案中必须至少要求超长随机密码、禁用危险命令、独立账号/前缀、失败告警。
- 日志原样记录是高风险选择，因此完整日志只给超级管理员，并通过权限、审计和访问记录控制。
- 不做任意 HTML/JS 广告上传。
- 不做插件市场或插件扩展系统。
- 不做白标。
- 单库逻辑隔离，不做每租户独立库。
- CPA 不计费，但做完整归因分析。
- 所有重大业务配置后台化并版本化。

主要风险：

- 原始事件永久保留会带来存储和查询压力，必须坚持 MySQL 热数据 + S3 Parquet 冷归档 + 聚合表。
- 完整 OAuth2、账务、风控、归因、三端后台和客服系统范围很大，实施时必须按模块逐个推进。
- Windows Server 2012 限制会影响部分现代依赖和运维方式，部署前需要专门做兼容性验证。
- Redis 仅强密码暴露公网端口安全风险较高，后续条件允许时应升级为 IP 白名单或 TLS。
