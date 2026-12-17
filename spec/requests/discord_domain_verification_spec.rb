# frozen_string_literal: true

require "rails_helper"

describe "Discord domain verification" do
  before { SiteSetting.moaclab_tools_enabled = true }

  it "serves the configured value as plain text at /.well-known/discord" do
    SiteSetting.moaclab_discord_domain_verification = "dh=0123456789abcdef"
    get "/.well-known/discord"
    expect(response.status).to eq(200)
    expect(response.media_type).to eq("text/plain")
    expect(response.body).to eq("dh=0123456789abcdef")
  end

  it "is served to anonymous visitors when login is required" do
    SiteSetting.login_required = true
    SiteSetting.moaclab_discord_domain_verification = "dh=0123456789abcdef"
    get "/.well-known/discord"
    expect(response.status).to eq(200)
    expect(response.body).to eq("dh=0123456789abcdef")
  end

  it "returns 404 when the value is empty" do
    SiteSetting.moaclab_discord_domain_verification = ""
    get "/.well-known/discord"
    expect(response.status).to eq(404)
  end

  it "returns 404 when the plugin is disabled" do
    SiteSetting.moaclab_tools_enabled = false
    get "/.well-known/discord"
    expect(response.status).to eq(404)
  end
end
