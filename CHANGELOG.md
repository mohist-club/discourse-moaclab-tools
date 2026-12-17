# Changelog

## 1.14.0 - 2026-12-17

- `GET /.well-known/discord` returns the new site setting `moaclab_discord_domain_verification` as plain text, for the Discord "Link your domain" check. The default is the value Discord gave moaclab.com; an empty value makes the address a 404. It is served without login and only while the plugin is enabled.
- No migration. Rolling back to 1.13.0 makes the address a 404 again; Discord keeps a domain it has already verified.

## 1.13.0 - 2026-12-08

- Categories get three community links, stored as category custom fields and edited in a new "Community links" section of the category settings page: `moaclab_website` (website), `moaclab_discord` (Discord invite) and `moaclab_qq` (QQ group number or join link). Website and Discord must be http(s) addresses; each value is at most 500 characters.
- The fields are preloaded with the site's categories (`category.custom_fields` on the client), so themes can show them without another request. The Redditish theme shows them in the category sidebar.
- No migration. Rolling back to 1.12.0 hides the settings section; saved values stay in `category_custom_fields` and come back on upgrade.

## 1.12.0 - 2026-12-07

- `/download` is now this plugin's own Ember route `moaclab-download`. Its content is a Landing Pages page (discourse-landing-pages) edited in the LP admin, read from the LP plugin's `/<path>.json` (`{ page: <body> }`); the path is the new client site setting `moaclab_download_landing_page` (default `desktop-client`). The page marks what to fill with data attributes and the plugin fills in the latest GitHub release: version, installer links and sizes, the visitor's system first, notices for the desktop client and phones (`lib/moaclab-release-links.js`). If the page is missing or empty, `/download` shows a link to the GitHub release page.
- The Instagram theme's own `/download` page (route `ig-download`) is retired in the theme; themes only link to `/download`.
- No migration. Rolling back to 1.11.0 leaves `/download` an empty application shell until a theme draws it again.

## 1.11.0 - 2026-12-03

- Guests are on the Typing leaderboard. Visitors who are not logged in can call `POST /moaclab-typing/runs/start` and `POST /moaclab-typing/runs`; all of them share one identity, stored under the system user and shown as a single leaderboard row named `Guest` (`guest: true`, no avatar or title). Guest runs follow the same token, duration and scoring checks and are rate limited per IP address. New site setting `moaclab_typing_guest_runs_enabled` (default on) turns this off. `me` on the leaderboard is the Guest's position for visitors.
- Leaving the leaderboard is no longer supported: `PUT /moaclab-typing/preferences`, the `moaclab_typing_hidden_from_leaderboard` current-user field and `hidden_from_leaderboard` in stats are removed, and users who had opted out are listed again. Their stored custom field rows are left in place and ignored.
- The leaderboard cache key changes so the new rows show at once. No migration; rolling back to 1.10.0 hides the Guest row and restores opt-outs.

## 1.10.0 - 2026-12-03

- Refresh-safe `/download` route (Discourse application shell) for the desktop client's download page, which the Instagram theme draws (its route `ig-download`, 1.52.0). No migration, no new settings; rolling back to 1.9.0 only makes a hard load of `/download` a 404 again.

## 1.9.0 - 2026-12-02

- Typing runs report raw speed and consistency next to WPM and accuracy. Raw speed (all keystrokes / 5 / minutes) is computed from the stored keystrokes, so older runs have it too.
- `POST /moaclab-typing/runs` accepts `samples`, the number of keys pressed in each second of the run. It is optional; when sent it must hold one value per second, each between 0 and 50, adding up to `keystrokes`, or the run is rejected with `samples`. Consistency (coefficient of variation of per-second speed mapped onto 0–100, Monkeytype style) is stored in the new nullable column `moaclab_typing_runs.consistency`; runs saved before 1.9.0 keep it empty.
- Leaderboard rows, personal bests and recent runs include `raw` and `consistency`. Ranking is still by WPM only. The leaderboard cache key changes so no row without the new fields is served after the upgrade.
- The migration only adds a nullable column; rolling back to 1.8.0 is safe.

## 1.8.0 - 2026-12-02

- Add Typing stats and leaderboards behind the new site setting `moaclab_typing_stats_enabled` (default off). Two new tables, `moaclab_typing_runs` and `moaclab_typing_bests`; the migration only creates tables, so rolling back to 1.7.0 is safe.
- `POST /moaclab-typing/runs/start` issues a one-time start token (Redis, 10 minutes). `POST /moaclab-typing/runs` stores a finished run: the token is required, the run must last at least its duration minus 2 seconds, and WPM / accuracy are recomputed from the raw counters.
- Only full Chinese word list runs without hard mode, with accuracy at or above `moaclab_typing_min_accuracy` (90) and WPM at or below `moaclab_typing_max_wpm` (250), count on the leaderboard. Faster runs are kept and flagged. Users submit at most `moaclab_typing_runs_per_day` (300) runs a day; staff are not limited.
- `GET /moaclab-typing/leaderboard?duration=&page=`: one all-time board per duration (15 / 30 / 60 / 90 s), best run per user, ties broken by who got there first, 50 per page, cached for 5 minutes, plus the viewer's live position. Opted-out, suspended, silenced, staged and inactive users are left out; only username, avatar and title are shown.
- `GET /moaclab-typing/stats` (own data only), `PUT /moaclab-typing/preferences` (leave or rejoin the leaderboard; users take part by default) and `DELETE /moaclab-typing/admin/runs/:id` (admins).
- Refresh-safe `/typing/stats` and `/typing/leaderboard` routes; the pages are drawn by the Typing theme component.
- Runs are deleted with the user. No typed text is stored, only counters.

## 1.7.0 - 2026-11-26

- Add private CAD source storage: `POST /moaclab-cad/sources` (logged-in users; STEP / STP / IGES / IGS / DXF / DWG; size limit from `moaclab_cad_source_max_size_mb`, default 100 MB) stores the original file outside `public/` (`/shared/moaclab-cad-sources` in production, overridable with `MOACLAB_CAD_SOURCE_DIR`).
- Add `GET /moaclab-cad/sources/:id`: only members of `moaclab_cad_source_download_groups` (default: admins) can download; everyone else gets 403. Responses are `attachment`, `private, no-store`.
- Add `can_download_moaclab_cad_sources` to the current user serializer so the CAD Viewer component can show a download button only to permitted users.
- Existing `/moaclab-cad/models` endpoints are unchanged.

## 1.6.1 - 2026-10-22

- 图纸列表同时收录 `drawings` 标签下的公开话题，同一话题不重复展示。
  Include public topics tagged `drawings` alongside existing CAD references without duplicates.
- 自动识别标签话题首帖的本站 CAD 附件；没有可预览附件的条目仅显示详情入口。
  Detect supported native CAD attachments in tagged first posts; topics without previewable files link to their details only.
- 保留权限过滤、搜索、格式筛选、分页与明确的不收录设置。
  Preserve visibility checks, search, format filtering, pagination and explicit listing opt-outs.
- 附件预览遵循登录后下载限制，忽略不存在或安全附件，不绕过站点权限。
  Respect login-required downloads and exclude missing or secure attachments without bypassing access controls.

## 1.6.0 - 2026-10-22

- `/viewer` 默认显示公开图纸列表，支持搜索、格式筛选、分页、帖子详情与模型预览。
  `/viewer` now opens the public drawing library with search, format filters, pagination, topic details and model previews.
- 图纸随首帖维护并自动收录，排除私信、受限类别、隐藏和删除的内容。
  Drawings follow their source topics automatically; private messages, restricted categories, hidden and deleted content are excluded.
- 支持独立本地预览和自愿分享流程，保留原生发帖确认；新增 GLB、GLTF、STL 和 OBJ 存储支持。
  Keep local previews separate from opt-in sharing through the native composer; add GLB, GLTF, STL and OBJ persistence.

## 1.5.11 - 2026-08-28

- Add CAD Viewer runtime `v055`.
- Add a DWG-to-DXF fallback path when direct DWG database reading returns no data.
- Improve the unsupported DWG error message for files LibreDWG still cannot decode.

## 1.5.10 - 2026-08-28

- Add CAD Viewer runtime `v054`.
- Remove LibreDWG's dynamic JavaScript invoker generation so DWG loading can run under Discourse CSP without `unsafe-eval`.

## 1.5.9 - 2026-08-28

- Add CAD Viewer runtime `v053`.
- Show supported file formats in the viewer header.
- Show the active uploaded file name inside the canvas.

## 1.5.8 - 2026-08-28

- Add CAD Viewer runtime `v052`.
- Add DWG persistent model upload/read support.
- Bundle LibreDWG WebAssembly runtime for browser-side DWG preview of common model-space 2D entities.

## 1.5.7 - 2026-08-26

- Add CAD Viewer runtime `v051`.
- Make the 3D canvas background theme-aware instead of hard-coding a near-white canvas: light mode uses a soft neutral grey, while dark mode uses a dark neutral surface.
- Watch Discourse theme attribute changes so the canvas background follows light/dark theme switches.

## 1.5.6 - 2026-08-26

- Add CAD Viewer runtime `v050`.
- Improve the default online preview composition with a less aggressive camera angle, more breathing room around thin keyboard parts, lower exposure, stronger readable shadow contrast, and less washed-out imported STEP / IGES materials.

## 1.5.5 - 2026-08-26

- Add CAD Viewer runtime `v049`.
- Fix the explode control for imported STEP / IGES models by calculating each part's explode vector from its actual bounding-box center relative to the whole model center.

## 1.5.4 - 2026-08-26

- Add CAD Viewer runtime `v048`.
- Tune the CAD preview renderer toward Autodesk-style appearance settings: shadow rendering, high pixel ratio, sharp-highlight lighting, light neutral canvas, and less overly-metallic imported STEP/IGES materials.
- Keep mesh wireframe disabled by default to avoid reintroducing the unwanted reference/grid-line look on thin models.

## 1.5.3 - 2026-08-26

- Add CAD Viewer runtime `v047`.
- Improve CAD preview readability with a light Autodesk-like canvas, higher pixel ratio, brighter multi-direction lighting, and better default front-facing views for thin parts.

## 1.5.2 - 2026-08-26

- Add CAD Viewer runtime `v046`.
- Remove the scene reference grid from embedded CAD previews for a cleaner model-only view.

## 1.5.1 - 2026-08-26

- Add CAD Viewer runtime `v045`.
- Default embedded model previews to solid mode, stop autorotation after load, and refit after the model is parsed.
- Surface an explicit error for empty parsed geometry and a warning for extremely thin geometry.

## 1.5.0 - 2026-08-26

- Add persistent CAD model upload and read endpoints for post embeds.
- Let published CAD previews reference stable model ids instead of pruneable Discourse upload short URLs.
- Keep model responses inline for viewer fetches without rendering a download link in posts.

## 1.4.0 - 2026-08-26

- Add CAD Viewer runtime `v044`.
- Support DXF local preview in the Discourse `/viewer` runtime.
- Keep the existing `v043` runtime for compatibility with older theme component versions.

## 1.3.0 - 2026-08-24

- Serve the CAD Viewer bundle and OCCT/Draco decoders from versioned plugin `public/` URLs.
- Remove the Viewer runtime's dependency on pruneable Discourse theme-upload URLs.

## 1.2.0 - 2026-08-21

- Add editable Title, Description and Keywords site settings for Typing and 3D Viewer.
- Keep localized client/server defaults when an override is left blank.

## 1.1.0 - 2026-08-21

- Add localized route titles for Typing and 3D Viewer.
- Add route-specific description, keywords and canonical metadata for direct loads and SPA navigation.

## 1.0.0 - 2026-08-21

- Register refresh-safe `/typing` and `/viewer` Rails shell routes.
- Add Ember route map entries for `moaclab-typing` and `moaclab-viewer`.
- Add placeholder route templates for the Typing and CAD Viewer Theme Components to mount into.
- Add `moaclab_tools_enabled` site setting.
- Replace the older single-purpose `discourse-moaclab-typing-route` plugin.
