# frozen_string_literal: true

describe "Moaclab download page" do
  before do
    SiteSetting.moaclab_tools_enabled = true
    # the test site has no Landing Pages page at this path
    SiteSetting.moaclab_download_landing_page = "desktop-client"
  end

  it "falls back to the GitHub release link when the landing page cannot be loaded" do
    visit "/download"

    expect(page).to have_css(
      ".moaclab-landing--download.is-empty a[href='https://github.com/mohist-club/mohist-club-moaclab-desktop/releases/latest']",
    )
  end

  it "shows only the GitHub link when no landing page is configured" do
    SiteSetting.moaclab_download_landing_page = ""
    visit "/download"

    expect(page).to have_css(".moaclab-landing--download.is-empty a[href*='github.com']")
  end
end
