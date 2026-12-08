import { i18n } from "discourse-i18n";

// 留空可以；填了就必须是 http(s) 网址，主题只会把这种值做成链接
function validateHttpUrl(name, value, { addError }) {
  const text = (value || "").trim();
  if (!text) {
    return;
  }
  let url;
  try {
    url = new URL(text);
  } catch {
    url = null;
  }
  if (!url || !["http:", "https:"].includes(url.protocol)) {
    addError(name, {
      title: i18n("discourse_moaclab_tools.category_links.title"),
      message: i18n("discourse_moaclab_tools.category_links.invalid_url"),
    });
  }
}

// 类别的社区链接（官网、Discord、QQ 群），存为类别自定义字段，
// 主题右栏从 category.custom_fields 读取显示。
const MoaclabCategoryLinks = <template>
  <@outletArgs.form.Section
    class="category-custom-settings-outlet moaclab-category-links"
    @title={{i18n "discourse_moaclab_tools.category_links.title"}}
  >
    <@outletArgs.form.Object @name="custom_fields" as |object|>
      <object.Field
        @name="moaclab_website"
        @title={{i18n "discourse_moaclab_tools.category_links.website"}}
        @type="input-url"
        @validate={{validateHttpUrl}}
        @format="large"
        as |field|
      >
        <field.Control placeholder="https://" />
      </object.Field>

      <object.Field
        @name="moaclab_discord"
        @title={{i18n "discourse_moaclab_tools.category_links.discord"}}
        @type="input-url"
        @validate={{validateHttpUrl}}
        @format="large"
        as |field|
      >
        <field.Control placeholder="https://discord.gg/" />
      </object.Field>

      <object.Field
        @name="moaclab_qq"
        @title={{i18n "discourse_moaclab_tools.category_links.qq"}}
        @type="input"
        @description={{i18n
          "discourse_moaclab_tools.category_links.qq_description"
        }}
        @format="large"
        as |field|
      >
        <field.Control />
      </object.Field>
    </@outletArgs.form.Object>
  </@outletArgs.form.Section>
</template>;

MoaclabCategoryLinks.shouldRender = (args, context) =>
  context.siteSettings.moaclab_tools_enabled;

export default MoaclabCategoryLinks;
