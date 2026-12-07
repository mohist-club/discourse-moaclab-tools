// Fills a landing page with the latest GitHub release. The page marks what
// to fill with data attributes, so the copy and layout stay in the LP admin:
//
//   [data-moaclab-release="owner/repo"]   root; the repository to read
//   a[data-release-asset="<regexp>"]      href = first asset whose name matches
//     [data-release-size]                 inside it: " · 12 MB"
//   [data-release-version]                "0.1.11"
//   [data-platform="macos|windows"]       the visitor's system gets .is-primary
//                                         and moves first among its siblings
//   [data-show-when="client|mobile"]      shown in the Moaclab desktop client
//                                         or on a phone ([hidden] otherwise)
//   [data-client-version]                 the desktop client's version
//   img[data-site-logo]                   the site's small logo; its [hidden]
//                                         wrapper is shown once set
//
// Without the GitHub API (offline, rate limited) the links keep the href the
// page gave them, normally the release page.

export const RELEASES_FALLBACK =
  "https://github.com/mohist-club/mohist-club-moaclab-desktop/releases/latest";

const REPO_PATTERN = /^[\w.-]+\/[\w.-]+$/;

export function detectPlatform(nav = window.navigator) {
  const ua = nav.userAgent || "";
  const platform = nav.userAgentData?.platform || nav.platform || "";
  if (/iPhone|iPad|iPod|Android/i.test(ua)) {
    return "mobile";
  }
  if (/Mac/i.test(platform) || /Macintosh/i.test(ua)) {
    return "macos";
  }
  if (/Win/i.test(platform) || /Windows/i.test(ua)) {
    return "windows";
  }
  return "other";
}

function desktopClient() {
  if (window.self !== window.top) {
    return null;
  }
  const app = window.moaclabDesktop;
  return app && typeof app.command === "function" ? app : null;
}

function sizeLabel(bytes) {
  return bytes ? ` · ${Math.max(1, Math.round(bytes / 1048576))} MB` : "";
}

function safeRegExp(source) {
  try {
    return new RegExp(source, "i");
  } catch {
    return null;
  }
}

function placePlatforms(root, platform) {
  const items = [...root.querySelectorAll("[data-platform]")];
  if (!items.length) {
    return;
  }
  const own =
    items.find((el) => el.dataset.platform === platform) ||
    items.find((el) => el.classList.contains("is-primary")) ||
    items[0];
  items.forEach((el) => el.classList.toggle("is-primary", el === own));
  own.parentElement?.prepend(own);
}

function showWhen(root, state) {
  root.querySelectorAll("[data-show-when]").forEach((el) => {
    el.hidden = !state[el.dataset.showWhen];
  });
}

async function fillRelease(root, repo, signal) {
  if (!REPO_PATTERN.test(repo)) {
    return;
  }
  const response = await fetch(
    `https://api.github.com/repos/${repo}/releases/latest`,
    { headers: { Accept: "application/vnd.github+json" }, signal }
  );
  if (!response.ok) {
    return;
  }
  const data = await response.json();
  const assets = Array.isArray(data.assets) ? data.assets : [];
  const version = String(data.tag_name || "").replace(/^v/, "");

  root.querySelectorAll("[data-release-version]").forEach((el) => {
    el.textContent = version;
  });

  root.querySelectorAll("a[data-release-asset]").forEach((link) => {
    const re = safeRegExp(link.dataset.releaseAsset);
    const asset = re && assets.find((a) => re.test(a.name || ""));
    const url = asset?.browser_download_url || "";
    if (!url.startsWith("https://github.com/")) {
      return;
    }
    link.href = url;
    link.querySelectorAll("[data-release-size]").forEach((el) => {
      el.textContent = sizeLabel(asset.size);
    });
  });
}

export function hydrateReleaseLinks(element, { logo, signal } = {}) {
  const root = element.querySelector("[data-moaclab-release]");
  if (!root) {
    return;
  }

  const platform = detectPlatform();
  const client = desktopClient();
  placePlatforms(root, platform);
  showWhen(root, { client: !!client, mobile: !client && platform === "mobile" });
  root.querySelectorAll("[data-client-version]").forEach((el) => {
    el.textContent = client?.version || "";
  });

  if (logo) {
    root.querySelectorAll("img[data-site-logo]").forEach((img) => {
      img.src = logo;
      img.closest("[hidden]")?.removeAttribute("hidden");
    });
  }

  fillRelease(root, root.dataset.moaclabRelease, signal).catch(() => {
    // offline, rate limited or left the page: keep the page's own links
  });
}
