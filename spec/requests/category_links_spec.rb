# frozen_string_literal: true

require "rails_helper"

describe "Moaclab category community links" do
  fab!(:admin)
  fab!(:category)

  before { SiteSetting.moaclab_tools_enabled = true }

  it "lets staff save the links as category custom fields" do
    sign_in(admin)

    put "/categories/#{category.id}.json",
        params: {
          name: category.name,
          color: category.color,
          text_color: category.text_color,
          custom_fields: {
            moaclab_website: "https://example.com",
            moaclab_discord: "https://discord.gg/example",
            moaclab_qq: "123456789",
          },
        }

    expect(response.status).to eq(200)
    category.reload
    expect(category.custom_fields["moaclab_website"]).to eq("https://example.com")
    expect(category.custom_fields["moaclab_discord"]).to eq("https://discord.gg/example")
    expect(category.custom_fields["moaclab_qq"]).to eq("123456789")
  end

  it "sends the links with the site's categories" do
    category.custom_fields["moaclab_website"] = "https://example.com"
    category.custom_fields["moaclab_qq"] = "123456789"
    category.save_custom_fields

    get "/site.json"

    expect(response.status).to eq(200)
    serialized = response.parsed_body["categories"].find { |c| c["id"] == category.id }
    expect(serialized["custom_fields"]).to include(
      "moaclab_website" => "https://example.com",
      "moaclab_qq" => "123456789",
    )
  end

  it "does not let regular users change the links" do
    sign_in(Fabricate(:user))

    put "/categories/#{category.id}.json",
        params: { name: category.name, custom_fields: { moaclab_website: "https://evil.example" } }

    expect(response.status).to eq(403)
    expect(category.reload.custom_fields["moaclab_website"]).to be_blank
  end
end
