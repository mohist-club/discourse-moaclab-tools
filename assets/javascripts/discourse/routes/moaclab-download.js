import { service } from "@ember/service";
import { ajax } from "discourse/lib/ajax";
import DiscourseRoute from "discourse/routes/discourse";
import { i18n } from "discourse-i18n";

// /download: the desktop client's page. The content is a Landing Pages page
// (discourse-landing-pages, path in moaclab_download_landing_page) edited in
// the LP admin; this plugin only owns the route and fills in the latest
// release (lib/moaclab-release-links.js).
export default class MoaclabDownloadRoute extends DiscourseRoute {
  @service siteSettings;

  async model() {
    const path = (this.siteSettings.moaclab_download_landing_page || "")
      .trim()
      .replace(/^\/+|\/+$/g, "");
    const logo =
      this.siteSettings.site_logo_small_url || this.siteSettings.site_logo_url;
    if (!path) {
      return { body: null };
    }
    try {
      // the LP plugin answers /<path>.json with { page: <body> }
      const result = await ajax(`/${encodeURIComponent(path)}.json`);
      const body = typeof result?.page === "string" ? result.page : null;
      return { body, logo };
    } catch {
      return { body: null, failed: true };
    }
  }

  titleToken() {
    return (
      this.currentModel?.title ||
      i18n("discourse_moaclab_tools.download.title")
    );
  }
}
