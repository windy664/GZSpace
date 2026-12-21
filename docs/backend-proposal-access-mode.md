# 提案：任务级访问模式（access_mode）

> 提出方：GZSpace 前端
> 目标读者：Ru41 后端维护者
> 状态：待评审，未实现

## 1. 要解决什么

Codex 桌面 App 的输入框旁有一个权限选择：**计划 / 变更前确认 / 自主 / 完全访问**。
它决定 agent 在一次任务里能做到什么程度、哪些操作需要人来批。

Ru41 目前只有**动作级审批**（每个风险操作产生一条 `Interaction`），没有任务级
模式。两者不冲突：模式决定「哪些操作还需要问人」，Interaction 仍是兜底通道。

`docs/usage.md`（commit `b4a6861`）已声明 access_mode 暂不支持。本提案给出
补齐它需要的最小改动面与语义，供实现时对齐。

## 2. 原则：模式只是界面层，后端按原生能力说话

**不强行把 Codex 的沙箱模型套到 pi 上。** 两个底座的「原生控制点」本来就不同：

| 底座 | 原生控制点 | 原生取值 |
|---|---|---|
| Codex | sandbox 模式 | `read-only` / `workspace-write` / `danger-full-access` |
| pi | 工具白名单 + 扩展列表 | `--tools read,write,…`、`--extension <file>` |

所以接口应该暴露**底座自己声明的能力**，前端照着渲染：

```json
// GET /api/v1/backends
{ "id": "codex",
  "access_modes": [
    {"id":"read_only","label":"只读","native":"sandbox=read-only"},
    {"id":"workspace_write","label":"可写工作区","native":"sandbox=workspace-write"},
    {"id":"full_access","label":"无限制","native":"sandbox=danger-full-access"}
  ]}
{ "id": "pi",
  "tool_presets": [
    {"id":"read_only","label":"只读工具","tools":"read,grep"},
    {"id":"standard","label":"标准工具","tools":"read,write,edit,bash"}
  ],
  "supports_access_modes": false
}
```

前端规则：

- 后端声明了什么就显示什么，**不发明选项**；
- 底座不支持（`supports_access_modes=false`）时，不显示模式菜单；
- 四种中文标签（计划/变更前确认/自主/完全访问）只有在后端给出**等价原生项**时才作为显示名使用，否则显示原生名称。

## 2.1 四种模式（仅当底座声明等价项时）

下表是「如果底座愿意提供这四种语义」，分别对应到什么原生能力。
`confirm` 是现有行为，其余三种都需要后端补齐。
|---|---|---|---|
| `plan` | 只读：浏览、检索、读文件 | 任何写/执行直接拒绝，**不产生 Interaction** | Codex：`--sandbox read-only`；pi：只读工具白名单 |
| `confirm` | 读写 + 执行 | **每个**风险操作都产生 Interaction（当前行为） | Codex：`workspace-write` + approval 走宿主通道 |
| `auto` | 读写 + 执行 | 低风险自动放行；高风险（删除、外网、资金、提交）仍产生 Interaction | Codex：`workspace-write` + 宿主策略过滤 |
| `full` | 全部 | 不产生 Interaction，直接执行 | Codex：`--dangerously-bypass-approvals-and-sandbox` |

> 默认值建议 `confirm`，与现有行为完全一致，升级不改变任何任务的表现。

## 3. 现状（代码位置）

| 位置 | 现状 |
|---|---|
| `CreateTask`（`src/ingress/http/mod.rs`） | 只有 `key / prompt / backend` |
| `AgentRequest`（`src/ports/agent.rs`） | `context / prompt / run_dir / contract / cancel`，无权限字段 |
| `RunContract` | 只有 `analysis_v1`，与权限无关 |
| Codex 适配器 `SandboxMode` | 只有 `Bypass` / `WorkspaceWrite`，且是**后端配置项**（`agents.codex.sandbox`），不是任务级 |
| pi `--tools` 白名单 | 是**后端配置项**（`[agent.pi].tools`），每次进程启动时传入；可改为任务级 |
| pi 沙箱 | 没有。文档写明「关闭工具属于启动配置，不是独立的操作系统沙箱」 |
| Codex 会话 | `approvalPolicy: never`，审批全部转发成 Interaction |
| Interaction | 已有 `task_id`（从 run 记录补齐），前端可精确归属卡片 |

## 4. API 变更

### 4.1 `POST /api/v1/tasks`

```json
{ "key": "ui:...", "prompt": "...", "backend": "pi", "access_mode": "auto" }
```

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `access_mode` | string | 否 | `plan` / `confirm` / `auto` / `full`；缺省取配置默认（建议 `confirm`） |

- 未知值 → `400 {"error":{"code":"invalid_argument",...}}`；
- 任务回显：`TaskDto` 增加 `access_mode`，前端据此在任务详情里显示。

### 4.2 配置

```toml
[agent]
# 新任务缺省模式；非法值启动时报错
default_access_mode = "confirm"
```

### 4.3 底座能力声明（可选但推荐）

`GET /api/v1/backends` 增加：

```json
{ "id": "pi", "access_modes": ["plan", "confirm", "auto", "full"] }
```

前端据此灰掉不支持的选项，而不是让用户选了才发现无效。

## 5. 端口 / 领域变更

```rust
// src/ports/agent.rs
pub enum AccessMode { Plan, Confirm, Auto, Full }

pub struct AgentRequest {
    // …现有字段
    pub access_mode: AccessMode,
}
```

`RunContract` 不动：权限是执行策略，不是结果契约。

## 6. 适配器映射

### 6.1 Codex

`src/adapters/agent/codex/exec.rs` 的 `SandboxMode` 增加 `ReadOnly`：

| access_mode | CLI 参数 |
|---|---|
| `plan` | `--sandbox read-only`（新增） |
| `confirm` | `--sandbox workspace-write`（现状） |
| `auto` | `--sandbox workspace-write` + 策略层过滤 |
| `full` | `--dangerously-bypass-approvals-and-sandbox` |

`session.rs` 的 `thread/start` 参数同理：`sandbox` 取 `read-only` / `workspace-write` / `danger-full-access`。

### 6.2 pi（`src/adapters/agent/pi/`）

pi 与 Codex 的能力不同，先说清楚：

| 能力 | Codex | pi |
|---|---|---|
| OS 沙箱 | ✅ `read-only` / `workspace-write` / `danger-full-access` | ❌ 没有（文档原话：关闭工具不是沙箱） |
| 工具白名单 | 由沙箱决定 | ✅ `--tools`（**每次进程启动**传，天然可做成任务级） |
| 原生审批 | approvalPolicy + 宿主通道 | ✅ `extension_ui_request`（select/confirm/input/editor） |
| 扩展 | 无 | ✅ `--extension` 显式加载 |

映射：

| access_mode | pi 做法 | 效果与限制 |
|---|---|---|
| `plan` | `--tools` 取 `config.tools` 与只读集合的交集（`read,grep,glob,…`），**不加载扩展** | 只能挡住「工具级」写操作；**不是 OS 沙箱**，agent 仍可读宿主可读文件。要真正隔离需容器只读挂载 |
| `confirm` | 工具集不变，`extension_ui_request` 全部转 Interaction（现状） | 与现在完全一致 |
| `auto` | 工具集不变；`confirm` 类型请求中低风险直接 accept，高风险仍转 Interaction | 策略在 `ui.rs` 里判断 |
| `full` | 工具集不变；所有 `confirm` 自动 accept，不转 Interaction | 注意：pi 没有 `danger-full-access`，`full` 只是「不再问」，不是「解除限制」 |

适配器需要改的点：

1. `PiConfig.tools` 从「后端配置」变成「后端默认 + 任务覆盖」——
   `AgentRequest.access_mode` 决定实际传给 `--tools` 的集合；
2. `plan` 时跳过 `--extension`（扩展可能自带副作用，白名单管不到）；
3. `ui.rs` 的请求转发前插入策略判断（同 Codex 的策略层，见第 7 节）；
4. `BackendDescriptor.access_modes` 对 pi 返回全部四种，但文档要写明 `plan`
   只是工具白名单、不是沙箱。

> 结论：**两个底座都能支持四种模式**，但 `plan` 的强度不同 ——
> Codex 是沙箱级只读，pi 是工具级只读。前端不必区分，后端在
> `BackendDescriptor` 里可以带一个 `plan_is_sandboxed: bool` 供界面提示。

## 7. 审批策略层（关键）

现状：适配器每遇到需要批准的动作就 `InteractionService::request(...)`，阻塞等人。
`Interaction` 已有 `dismiss_response`（超时兜底），可以复用它实现「自动放行」：

```
适配器请求批准
   ↓
PolicyLayer::decide(access_mode, risk, request)
   ├─ plan    → 拒绝（返回 reject，不落库、不打扰用户）
   ├─ confirm → 落库 + 等用户（现状）
   ├─ auto    → risk=low ? 直接 accept : 落库等用户
   └─ full    → 直接 accept
```

- **风险分级**来自适配器：给 `Interaction` 增加可选 `risk: "low"|"high"`
  （或由 `method` 映射：`file_write`=low、`shell_delete`=high、`network_post`=high）。
- 自动放行不要伪造「用户已答复」的记录：`response` 写清楚来源
  （例如加 `decided_by: "policy"`），审计时能区分。
- `auto` 的判定表建议先硬编码，别做学习/推断。

## 8. 安全与审计

1. `full` 模式必须显式选择，且**不能**成为默认；任务详情里常驻显示当前模式。
2. `plan` 的只读必须是**沙箱级**（Codex `read-only`），不能只靠提示词。
3. 每次自动放行写一条日志：`task_id / tool / risk / mode`，便于事后追。
4. `Interaction` 增加 `decided_by: "user" | "policy" | "expired"`，避免把自动决策
   混进用户意向统计。

## 9. 兼容与迁移

| 场景 | 行为 |
|---|---|
| 旧客户端不带 `access_mode` | 用 `default_access_mode`（建议 `confirm`） |
| 旧任务记录没有该字段 | 读出来视为 `confirm` |
| 客户端传未知值 | `400 invalid_argument` |
| 底座不支持某模式 | 400，或回退到 `confirm` 并在响应里注明（推荐前者，避免静默降级） |

迁移只需给 `tasks` 表加一列 `access_mode TEXT`（可空，空即 confirm）。

## 10. 验收测试（后端）

1. `plan`：让 agent 尝试写文件 → 文件不存在，**没有** Interaction，任务以失败/受限结束；
2. `confirm`：同样的动作 → 产生一条 Interaction，用户在 API 里回复 accept 后继续；
3. `auto`：低风险动作（读文件/写草稿）→ 不产生 Interaction；高风险（删除）→ 产生；
4. `full`：任何动作 → 不产生 Interaction，直接执行；
5. 未知 `access_mode` → 400；
6. 旧任务读出来 → 按 confirm 处理；
7. 审计：三种自动决策各写一条日志，`decided_by` 正确。

## 11. 前端契约（已就绪，等后端）

前端已经把四模式 UI 写好又按 `docs/usage.md` 撤下（代码在 `154b2b4`）。后端接上后
只需恢复，无需重做。前端期望：

| 需求 | 用途 |
|---|---|
| `CreateTask.access_mode` | 发任务时带模式 |
| `TaskDto.access_mode` | 任务页显示「此任务以 X 模式运行」 |
| `BackendDescriptor.access_modes` | 菜单里灰掉不支持的项 |
| `Interaction.task_id`（已有） | 审批卡片精确挂到对应回合 |
| `Interaction.risk`（可选） | 卡片上标「高风险」 |

## 12. 分阶段

| 阶段 | 内容 |
|---|---|
| M1 | `AccessMode` 枚举 + API 字段 + 迁移 + `confirm` 行为不变 |
| M2 | Codex `read-only` 沙箱 + `plan` 生效 |
| M3 | 策略层 + `auto` 风险分级 |
| M4 | `full` + 审计字段 + 前端恢复 UI |
