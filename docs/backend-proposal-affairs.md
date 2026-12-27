# 办事卡片（ehall 事务中心）接入提案

> **一句话**：请后端用 Ru41 已有的 CAS 会话拉 ehall 的页签与 68 张卡片，
> 归一化成 `affairs/tabs` + `affairs` 两个只读接口；点开表单/第三方系统时，
> 再用 `affairs/{id}/launch` 换一次性 ST 返回启动 URL。前端卡片页已按契约写完，
> 接口一上线自动切真数据。


> 目标：侧栏「办事」页把 ehall 的 **办事大厅 / 应用中心 / 学工事务** 变成原生卡片，
> 不再嵌整站网页。2026-12-25 用 Ru41 的 CAS 会话实际登录抓取确认。

## 1. 已确认的事实（实测）

- ehall 是 React SPA：`https://ehall.gzus.edu.cn/#/affairs/copyAllAffairs?id=bsdt`
- 未登录访问任意 `/api/**` → 302 到根；登录走：
  `GET /auth?service=…` → 302 `https://cas.gzus.edu.cn/lyuapServer/login?service=https://ehall.gzus.edu.cn/shiro-cas`
- 用 Ru41 已有的 CAS TGT 换 ST（`POST /v1/tickets/{TGT}`，service 固定为 `…/shiro-cas`），
  再 `GET /shiro-cas?ticket=ST` 即种下 `Authorization`（JWT，sub=学号，aud=pc）与 `customsid`。
- 之后带 Cookie 调只读接口全部可用。

### 三个入口其实就是三个「页签」

`GET /api/global/templateType/myPage` 返回用户自己的页签：

| id | 名称 | 页面 | 分类（sort） |
|---|---|---|---|
| home | 我的主页 | `/index` | — |
| bsdt | 办事大厅 | `/affairs/copyAllAffairs?id=bsdt` | 一网通办类 / 流程统计 / 学生请假申请 / 学生课室申请 |
| yyzx | 应用中心 | `…?id=yyzx` | 业务应用类 |
| xgsw | 学工事务 | `…?id=xgsw` | 学工管理 |
| 11 | 安全中心 | `https://cas.gzus.edu.cn/aqzx/` | — |

### 卡片列表接口

`GET /api/affair/uis/affairs?pageNum=1&pageSize=100` → 68 张卡片（一次够用），
每张卡片关键字段：

```json
{
  "id": "a0c4de2c-…",
  "name": "智慧树AI教学中心",
  "departmentName": "教务处",
  "types": [{"id": "e2f8897b-…", "name": "业务应用类", "affairId": "a0c4de2c-…"}],
  "url": "https://zhsoc.zhihuishu.com/",
  "phoneUrl": "https://zhsoc.zhihuishu.com/",
  "processId": null,
  "jumpType": "1",
  "isOffline": 0,
  "heatTotal": 98,
  "isCollect": 0,
  "logo": "7d047084-…",
  "buttonName": "办理",
  "appStatus": 1
}
```

实测分布：

| 分类 | 张数 | 形态 |
|---|---|---|
| 办事大厅（一网通办类等） | 48（2026-12-25 实测 total） | **表单**：`processId` 非空，URL 形如 `/bpm/r?wf_num=…&processId=…` |
| 应用中心（业务应用类） | 12 | **跳转链接**：第三方系统，自带 SSO 入口 |
| 学工事务（学工管理） | 6 | **跳转链接**：sm/n2c/ehall 子站 |

`jumpType` 目前全是 `1`，不能用来区分形态；**用 `processId` 是否为空** 判断更可靠。
最终以 `types[].id` 对应 `myPage.sort[].id` 归入页签；无 `types` 的卡片丢弃或归「其他」。

## 2. 建议的后端接口（前端只读 JSON）

```
GET  /api/v1/affairs/tabs
→ [{ "id": "bsdt", "name": "办事大厅", "categories": [{"id":"…","name":"一网通办类"}] }, …]

GET  /api/v1/affairs?tab=bsdt&page=1&size=100&q=政审
→ {
    "total": 46,
    "items": [{
      "id": "二级学院代申请政审",
      "name": "二级学院代申请政审",
      "department": "学生处(党委学生工作部)",
      "category_id": "ed3a7e2e-…",
      "category": "一网通办类",
      "kind": "form" | "link",
      "url": "https://ehall.gzus.edu.cn/bpm/r?wf_num=…&processId=…",
      "logo_url": "…",          // 可选，后端代理取图
      "heat": 98,
      "collected": false
    }]
  }
```

- 服务端做 CAS 登录 + 拉列表 + 归一化，前端不解析 HTML。
- 缓存 10–30 分钟；`myPage` 页签与 68 张卡片很小（~67KB），一次拉全量内存即可。
- 登录失效时后端自动重登（复用 `CasClient` 三级兜底），前端无感。

## 2.5 表单：后端取表单内容 → 前端原生填写 → 后端提交（**不走链接跳转**）

⚠️ **更正**：表单类卡片（`kind=form`）**不要**返回 launch URL，也不要让前端跳 ehall 网页。
正确链路是：

```
后端用 ehall 会话取到 BPM 表单定义
  → 归一化成字段 schema 返回给前端
  → 前端原生控件填写 + 校验
  → 前端把 values 交回后端
  → 后端用 ehall 会话提交，返回 instance_id
```

只有 `kind=link`（第三方系统/子站）才用 `affairs/{id}/launch` 跳转。

### 契约

```http
GET /api/v1/affairs/{id}/form
→ {
    "title": "二级学院代申请政审",
    "description": "请如实填写",
    "submit_label": "提交",
    "fields": [
      {"key":"name","label":"姓名","type":"text","required":true,"maxLength":32},
      {"key":"reason","label":"申请理由","type":"textarea","required":true},
      {"key":"type","label":"类型","type":"select",
       "options":[{"value":"a","label":"在读"},{"value":"b","label":"往届"}]},
      {"key":"date","label":"日期","type":"date"},
      {"key":"agree","label":"承诺","type":"checkbox","required":true,
       "help":"我已确认以上信息真实有效"}
    ]
  }
```

前端已支持：`text / textarea / number / select / radio / checkbox / date`，
以及 `upload`（附件）。其它控件（动态表格、级联等）请后端也映射；暂时映射不了的，
前端会显示「暂时无法提交」，**不会退回网页**。

```http
POST /api/v1/affairs/{id}/submit
{ "values": {"name":"张三","reason":"…","type":"a","agree":true} }
→ 200 {"ok":true,"instance_id":"…","message":"申请已提交"}
→ 200 {"ok":false,"errors":{"name":"学号不在籍"}}
```

后端职责：

- 从 BPM（`wf_num` / `processId`）取表单定义并映射成 schema；
- 提交时按 BPM 要求组装、回传 `instance_id`；
- 校验后端为准；前端只做必填/格式的即时提示；
- 附件如需上传，按下面的契约提供 `POST /affairs/{id}/attachments`。

### 附件上传（前端已实现，等后端接口）

schema 里的附件字段：

```json
{
  "key": "__file_file1",
  "label": "附件",
  "type": "upload",
  "required": true,
  "accept": ["pdf", "jpg", "png"],
  "max_size": 10485760,
  "multiple": true
}
```

`accept` / `max_size` / `multiple` 可省略（省略时前端不限类型、不限大小、允许多选）。

```http
POST /api/v1/affairs/{id}/attachments
Content-Type: multipart/form-data

file=@材料.pdf
field_key=__file_file1

→ 200 {"ok":true,"attachment_id":"att_123","name":"材料.pdf","size":123456}
→ 200 {"ok":false,"message":"文件超过 10MB"}
```

提交时前端把附件 id 数组放进对应字段：

```json
{
  "values": {
    "name": "张三",
    "__file_file1": ["att_123"]
  }
}
```

后端职责：

- 用 ehall 会话把文件传到 BPM 的附件服务，返回稳定的 `attachment_id`；
- 提交时把 id 换成 BPM 需要的 `__file_*` 隐藏字段值，随表单一起 POST；
- 未提交的附件要有过期清理；
- 表单字段里的 `help` 不必再写「附件暂不支持」，前端会自己提示类型/大小。

⚠️ 联调时**不要代用户点提交**：先用测试账号或只验 schema，再让真人确认提交。

## 3. 点开卡片：传导链怎么处理

关键点：**表单和大多数链接都不是「一个裸 URL」**，它们背后是各自的 SSO 服务：

| 目标 | 入口 URL | 需要的 service |
|---|---|---|
| ehall 表单（**不走这里**） | — | 表单走后端 schema + submit，不跳网页 |
| 教务 | `https://jwxt.gzus.edu.cn/sso/lyiotlogin` | `{jwxt}/sso/lyiotlogin` |
| 第二课堂 | `https://n2ca.gzus.edu.cn/gzuslogin` | 对应子站 service |
| 图书馆 | `https://unified-auth.chaoxing.com/…/cas/gzus/ind…` | 超星侧 service |
| 校外无 SSO | `https://zhsoc.zhihuishu.com/` | 直接打开 |

所以**「打开」这件事也应由后端生成入口**，前端只负责在 WebView 里跟着跳：

```
POST /api/v1/affairs/{id}/launch
→ { "url": "https://ehall.gzus.edu.cn/shiro-cas?ticket=ST-…", "target": "https://ehall.gzus.edu.cn/bpm/r?…", "expires_at": 1798… }
```

- 后端按目标域名选 CAS service、换一次性 ST，拼成启动 URL；
- 前端 WebView 先加载 `url`（种下会话），再跳到 `target`；
- ST 一次性、几分钟过期，比把 Cookie/JWT 交给前端安全；
- 校外纯链接直接返回原 URL，`kind=link`。

前端只做两件事：**卡片渲染 / 搜索分类**，以及**用 WebView 打开后端给的 launch URL**。

WebView 五端已统一（`webview_all`，API 兼容 `webview_flutter`）：

| 平台 | 引擎 |
|---|---|
| Android | 系统 WebView |
| iOS / macOS | WKWebView |
| Windows | WebView2 Runtime |
| Linux | WebKitGTK 4.1（构建机需 `webkit2gtk-4.1` 开发包） |

## 4. 会不会卡

不会：列表是一次性 JSON，68 张卡片渲染成原生卡片；WebView 只在点开某张表单时出现，
而且只加载一张表单页，不是整站。真正会卡的是「把事务中心整站塞进 WebView 当 UI」，
这正是本方案要避免的。

## 5. 前端已按这个契约写好（只等接口）

`lib/ui/affairs/affairs_page.dart` 已经在调 `affairs.list`，字段按下面解析；
接口一上线就自动从演示数据切到真数据（失败时保持演示数据并显示「演示数据」角标）。

```json
{
  "meta": { "success": true },
  "data": [
    {
      "id": "a0c4de2c-2c16-4deb-89bc-d5084b506f68",
      "name": "智慧树AI教学中心",
      "department": "教务处",
      "tab": "yyzx",
      "category": "业务应用类",
      "kind": "link",
      "url": "https://zhsoc.zhihuishu.com/",
      "heat": 98
    },
    {
      "id": "b3c1…",
      "name": "二级学院代申请政审",
      "department": "学生处(党委学生工作部)",
      "tab": "bsdt",
      "category": "一网通办类",
      "kind": "form",
      "url": "https://ehall.gzus.edu.cn/bpm/r?wf_num=R_S003_B036&processId=…",
      "heat": 3
    }
  ]
}
```

字段约定：

| 字段 | 说明 |
|---|---|
| `tab` | `bsdt` / `yyzx` / `xgsw`，来自 `myPage.sort[]` 的归属 |
| `category` | `types[].name`（一网通办类、业务应用类、学工管理…） |
| `kind` | `processId` 非空 → `form`，否则 `link` |
| `url` | 原样返回 `url`（空则用 `phoneUrl`） |

## 6. 验收用例（后端自测）

1. 未登录/会话过期 → 后端自动 CAS 重登，接口仍 200；
2. `affairs/tabs` 返回 3 个页签，数量与 `myPage` 一致；
3. `affairs?tab=bsdt` 48 条、`yyzx` 12 条、`xgsw` 6 条（以接口 total 为准）；
4. `q=政审` 过滤后只剩名称/部门/分类命中的卡片；
5. `POST affairs/{id}/launch` 返回的 URL 在无会话的浏览器里打开，
   能落到目标页而不是登录页；ST 复用第二次应失败（一次性）。

## 7. 实现顺序

1. 后端：`affairs/tabs` + `affairs` 两个只读接口（CAS 会话 + 归一化 + 缓存）。
2. 前端：办事项页接真数据（当前为演示数据，字段已对齐）。
3. 后端：`affairs/{id}/launch` 换 ST。
4. 前端：WebView 打开 launch URL（按平台降级）。
