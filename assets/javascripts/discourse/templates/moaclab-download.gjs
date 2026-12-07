import { htmlSafe } from "@ember/template";
import { modifier } from "ember-modifier";
import { i18n } from "discourse-i18n";
import {
  hydrateReleaseLinks,
  RELEASES_FALLBACK,
} from "../lib/moaclab-release-links";

// The landing page's HTML is written by administrators in the LP admin and
// rendered by the LP plugin on the server, the same trust level as
// /custom-services. Scripts inside it do not run here.
const hydrate = modifier((element, [logo]) => {
  const controller = new AbortController();
  hydrateReleaseLinks(element, { logo, signal: controller.signal });
  return () => controller.abort();
});

<template>
  {{#if @model.body}}
    <div
      class="moaclab-landing moaclab-landing--download"
      {{hydrate @model.logo}}
    >
      {{htmlSafe @model.body}}
    </div>
  {{else}}
    <div class="moaclab-landing moaclab-landing--download is-empty">
      {{#if @model.failed}}
        <p>{{i18n "discourse_moaclab_tools.download.error"}}</p>
      {{/if}}
      <p>
        <a href={{RELEASES_FALLBACK}} rel="noopener noreferrer">
          {{i18n "discourse_moaclab_tools.download.releases"}}
        </a>
      </p>
    </div>
  {{/if}}
</template>
