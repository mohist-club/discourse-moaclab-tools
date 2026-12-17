# Discourse Moaclab Tools

Moaclab Discourse companion plugin for the Typing and CAD Viewer theme components.

It registers first-class Discourse pages:

- `/typing` -> Ember route `moaclab-typing`
- `/viewer` -> Ember route `moaclab-viewer`
- `/download` -> Ember route `moaclab-download` (1.12.0): shows the Landing Pages page named by `moaclab_download_landing_page` (default `desktop-client`) and fills in the latest desktop client release from GitHub

Standalone pages such as `/download` keep their content in the Landing Pages plugin (source in the maintenance repository's `landing-pages/`); this plugin only owns the route and the page behaviour. Themes link to them and do not draw them.

## Discord 域名验证 / Discord domain verification (1.14.0)

`/.well-known/discord` 以纯文本返回站点设置 `moaclab_discord_domain_verification` 的值（Discord「关联您的域名」给出的 `dh=...`），游客可访问。Discord 换了值时在后台改这个设置即可，不用 rebuild；留空则返回 404。

## 类别社区链接 / Category community links (1.13.0)

类别设置页多一个「社区链接」分区，可填官网、Discord、QQ 群（群号或加群链接），存为类别自定义字段 `moaclab_website`、`moaclab_discord`、`moaclab_qq`，随 `site.categories` 下发到浏览器（`category.custom_fields`）。官网和 Discord 必须是 http(s) 网址。显示由主题负责：Redditish 主题在类别页右栏显示。

## Typing Stats / 打字统计与排行 (1.8.0, 1.9.0, 1.11.0)

站点设置 `moaclab_typing_stats_enabled` 打开后，登录用户每跑完一轮，Typing 组件把计数提交到插件，插件保存成绩、维护每个时长的个人最佳，并提供个人统计和排行接口。默认关闭；关闭时接口返回 404，已保存的成绩保留。

- 计分：WPM 与准确率由服务端按正确字符数、按键数和时长重算，不使用浏览器报上来的值。只存计数，不存输入的文字。
- 原始与稳定性（1.9.0）：原始速度 = 全部按键 / 5 / 分钟，由已存的按键数算出，旧成绩同样有值。稳定性由组件随成绩提交的每秒按键数算出（每秒速度的变异系数映射到 0–100，越平稳越高），存入新字段 `consistency`；1.9.0 之前的成绩为空。每秒按键数必须一秒一个、单秒不超过 50 次、总和等于按键数，否则拒收。排名仍只按 WPM。
- 防刷：开始时领取一次性凭证（10 分钟有效），提交时间不得早于所选时长减 2 秒；按键速率、计数自洽性和每日轮数都有上限。超过 `moaclab_typing_max_wpm` 的成绩保存并标记，不进排行，管理员可删除单条成绩。
- 排行：每个时长（15 / 30 / 60 / 90 秒）一个总榜，只计全部词库、中文、非困难模式、准确率 ≥ `moaclab_typing_min_accuracy` 的成绩；每人取最好的一轮，同分先达到者在前；每页 50 名，缓存 5 分钟。所有登录用户都参与，不能退出（1.11.0 起）。
- 游客（1.11.0）：未登录访客也能提交成绩，所有访客共用一个身份，成绩存在系统用户名下，排行榜上显示为一行 `Guest`；按 IP 限制每天轮数。站点设置 `moaclab_typing_guest_runs_enabled`（默认开）可关闭。个人统计仍需登录。
- 页面：`/typing/stats`、`/typing/leaderboard` 由本插件注册路由，界面由 Typing 主题组件绘制。

| 接口 | 权限 |
| --- | --- |
| `POST /moaclab-typing/runs/start` | 登录 |
| `POST /moaclab-typing/runs` | 登录 |
| `GET /moaclab-typing/leaderboard?duration=&page=` | 与站点可见性一致 |
| `GET /moaclab-typing/stats?duration=&page=` | 登录，仅本人 |
| `PUT /moaclab-typing/preferences` | 登录 |
| `DELETE /moaclab-typing/admin/runs/:id` | 管理员 |

1.8.0 adds two tables (`moaclab_typing_runs`, `moaclab_typing_bests`); 1.9.0 adds the nullable column `moaclab_typing_runs.consistency`. Both require a rebuild. The migrations only add tables and a column, so rolling back to 1.8.0 or 1.7.0 leaves them unused.

## Drawing Library / 图纸列表 (1.6.0)

`/viewer` now displays public drawing topics. `/viewer?mode=preview` keeps local
preview available without uploading a file. Existing `id`, `upload`, `url` and
`embed=1` preview links continue to work with CAD Viewer component 0.5.0.

默认入口展示图纸列表，可搜索名称、筛选格式、查看原帖或打开预览。每张图纸仍在
原帖维护：标题取话题标题，封面取首帖首张非表情图片，模型取首帖的有效
`[moaclab-3d ...]`。仅收录公开、未隐藏、未删除的普通话题；不收录私信和受限类别。
首帖中的代码块和引用示例不收录，`listed="false"` 可排除单个预览引用。

上传流程：打开模型 → 勾选“分享到图纸列表” → 发布图纸 → 原生编辑器确认发布。
发布成功即自动进入列表，无需另建目录记录。未分享的本地模型不会上传。
需要登录才能分享；原生发帖权限、类别权限和审核规则继续生效。

`GET /moaclab-cad/drawings.json` accepts `q`, `format_filter` and a `before` cursor.
It returns up to 24 topic-backed entries and `next_before`; no public response cache
is used. Every request rechecks topic visibility. CAD file uploads are capped at 25 MiB.

Deploy the plugin and component together. No database migration is required.
Keep the existing versioned viewer runtime (`v055`); no renderer change is needed.

The plugin provides Rails shell routes, Ember route definitions, refresh-safe URL handling, and the versioned CAD Viewer runtime under `/plugins/discourse-moaclab-tools/viewer/`. The Typing and CAD Viewer interfaces remain in their separate Discourse Theme Components.

The CAD runtime lives in the plugin rather than Theme Component uploads. Discourse can prune or replace upload-backed asset URLs, while plugin `public/` assets keep a stable path across browsers and caches. Rebuild this plugin before installing a CAD Viewer component that references a newer runtime version. Version `1.5.11` publishes Viewer runtime `v055` with a DWG-to-DXF fallback path, a Discourse CSP-safe DWG decoder path, supported-format labeling, the active file name inside the canvas, DWG preview support, DXF local preview support, embedded-preview fit fixes, clean model-only previews, theme-aware canvas backgrounds, balanced product-style camera defaults, Autodesk-like preview lighting, shadow rendering, clearer material response, fixed STEP/IGES explode vectors, and persistent CAD model endpoints for post embeds.

## CAD Model Embed Storage

The CAD Viewer Theme Component posts model embeds by uploading the model file to this plugin first, then inserting a shortcode such as:

```md
[moaclab-3d id="0123456789abcdef" ext="step" title="example.step"]
```

The model file is served back through `/moaclab-cad/models/:id` with `Content-Disposition: inline`, so anonymous readers can preview public topic embeds from another browser without needing the uploader's local file. Supported persistent model extensions are `step`, `stp`, `igs`, `iges`, `dxf`, and `dwg`. The post still uses a normal Discourse image upload for the preview screenshot.

## Route TDK

Typing and Viewer route metadata is owned by this plugin because it owns the real `/typing` and `/viewer` routes.

- Browser title, description and keywords: `config/locales/client.en.yml` and `config/locales/client.zh_CN.yml`
- Direct-load/crawler title, description and keywords: `config/locales/server.en.yml` and `config/locales/server.zh_CN.yml`
- Client metadata lifecycle: `assets/javascripts/discourse/lib/moaclab-tool-meta.js`
- Server metadata hooks: `plugin.rb`

Keep the client and server strings aligned when editing TDK. Theme Component interface labels in `moaclab-typing` and `moaclab-cad-viewer` do not control page metadata.

Administrators can override the localized defaults under **Admin → Plugins → Moaclab Tools → Settings** using the six `moaclab_*_meta_*` fields. Leaving a field empty keeps the language-pack value.

## Why this plugin exists

Theme Components alone cannot create server-backed Discourse routes. Earlier `/?typing` and `/?viewer` query-parameter URLs stayed inside the Discovery route, which could leave Home, category, or tool sidebar entries selected at the same time.

Real routes let Discourse handle page teardown, direct refresh, browser back/forward, and current-route sidebar state correctly.

## Install With app.yml

Add this repository to `/var/discourse/containers/app.yml`:

```yml
hooks:
  after_code:
    - exec:
        cd: $home/plugins
        cmd:
          - git clone https://github.com/mohist-club/discourse-moaclab-tools.git
```

Then rebuild the Discourse app container:

```sh
cd /var/discourse
./launcher rebuild app
```

If the final GitHub repository owner or name changes, replace the clone URL above before release. Current proposed target is `mohist-club/discourse-moaclab-tools`; do not publish or tag it until the owner and permissions are confirmed.

## Theme Components

After the plugin rebuild finishes, install or update these Theme Components from the Discourse admin UI:

- `moaclab-typing.zip`
- `moaclab-cad-viewer.zip`

Enable each component on the active theme. The components provide UI, browser storage, and sidebar links; this plugin makes `/typing` and `/viewer` true Discourse routes and serves the CAD Viewer runtime.

## Private CAD Sources (1.7.0)

Shared posts preview a public GLB mesh. The original STEP / IGES / DXF / DWG can additionally be stored privately:

- `POST /moaclab-cad/sources` (logged in) stores the file outside `public/`, in `/shared/moaclab-cad-sources` on the production container (persistent across rebuilds). Set `MOACLAB_CAD_SOURCE_DIR` to use another path.
- `GET /moaclab-cad/sources/:id` streams the file only to members of `moaclab_cad_source_download_groups` (default: admins). Everyone else, including the uploader, gets 403.
- `current_user.can_download_moaclab_cad_sources` tells the theme component whether to show a download button. Hiding the button is only UX; the server check is the boundary.
- Discourse backups do not include this directory. Back up `/shared/moaclab-cad-sources` separately.
- nginx `client_max_body_size` must be at least `moaclab_cad_source_max_size_mb` (default 100 MB).

## Replacing The Old Route Plugin

If `discourse-moaclab-typing-route` is installed, remove it from `app.yml` before adding this plugin. The old plugin only registered the `/typing` Rails shell and will conflict with this plugin.

## Release Process

1. Update `# version:` in `plugin.rb`.
2. Update `CHANGELOG.md`.
3. Run the request specs in a Discourse development/test environment.
4. Commit the standalone plugin root.
5. Push to the confirmed GitHub repository default branch.
6. Create a signed or annotated tag such as `v1.0.0`.
7. Publish a GitHub Release with the changelog entry and the app.yml clone URL.

Discourse production installs should clone from GitHub instead of uploading this plugin as a Theme Component.

## Moaclab Production Boundary

This repository is only for the Discourse plugin. The main `moaclab.com` website continues to publish through the Moaclab home repository, GitHub Actions, the `hostinger` branch, and Hostinger. Do not bind `moaclab.com` to Sites for this plugin release.
