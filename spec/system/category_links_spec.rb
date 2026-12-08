# frozen_string_literal: true

describe "Moaclab category community links" do
  fab!(:admin)
  fab!(:category)

  let(:category_page) { PageObjects::Pages::Category.new }
  let(:form) { PageObjects::Components::FormKit.new(".form-kit") }
  let(:banner) { PageObjects::Components::DFloatingControlBar.new }
  let(:toasts) { PageObjects::Components::Toasts.new }

  before do
    SiteSetting.moaclab_tools_enabled = true
    sign_in(admin)
  end

  it "saves the website, Discord and QQ group from the category settings" do
    category_page.visit_settings(category)

    form.field("custom_fields.moaclab_website").fill_in("https://example.com")
    form.field("custom_fields.moaclab_discord").fill_in("https://discord.gg/example")
    form.field("custom_fields.moaclab_qq").fill_in("123456789")
    banner.click_save

    expect(toasts).to have_success(I18n.t("js.saved"))
    category.reload
    expect(category.custom_fields["moaclab_website"]).to eq("https://example.com")
    expect(category.custom_fields["moaclab_discord"]).to eq("https://discord.gg/example")
    expect(category.custom_fields["moaclab_qq"]).to eq("123456789")
  end

  it "rejects a link that is not an http(s) address" do
    category_page.visit_settings(category)

    form.field("custom_fields.moaclab_website").fill_in("javascript:alert(1)")
    banner.click_save

    expect(form.field("custom_fields.moaclab_website")).to have_errors(
      I18n.t("js.discourse_moaclab_tools.category_links.invalid_url"),
    )
    expect(category.reload.custom_fields["moaclab_website"]).to be_blank
  end
end
