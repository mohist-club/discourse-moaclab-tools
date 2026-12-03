# frozen_string_literal: true

require "rails_helper"

describe "Moaclab Typing stats" do
  fab!(:user)
  fab!(:other) { Fabricate(:user) }
  fab!(:third) { Fabricate(:user) }
  fab!(:admin)

  before do
    SiteSetting.moaclab_tools_enabled = true
    SiteSetting.moaclab_typing_stats_enabled = true
    Discourse.cache.clear
  end

  # nil plays as a guest.
  def start_token(someone)
    someone ? sign_in(someone) : reset!
    post "/moaclab-typing/runs/start.json"
    expect(response.status).to eq(200)
    response.parsed_body["token"]
  end

  # Submits a run as if the user typed for `duration` seconds. 5 correct chars
  # per word, so wpm = correct / 5 / (duration / 60).
  def submit(someone, duration: 30, correct: 300, keystrokes: nil, wait: nil, token: nil, **extra)
    token ||= start_token(someone)
    freeze_time((wait || duration).seconds.from_now)
    post "/moaclab-typing/runs.json",
         params: {
           token: token,
           duration: duration,
           wordlist: "random",
           language: "zh",
           hard: false,
           correct_chars: correct,
           keystrokes: keystrokes || correct,
           best_streak: [correct, 10].min,
         }.merge(extra)
    response.parsed_body
  end

  describe "feature switch" do
    it "returns 404 everywhere while stats are disabled" do
      SiteSetting.moaclab_typing_stats_enabled = false
      sign_in(user)
      post "/moaclab-typing/runs/start.json"
      expect(response.status).to eq(404)
      get "/moaclab-typing/leaderboard.json", params: { duration: 30 }
      expect(response.status).to eq(404)
      get "/moaclab-typing/stats.json"
      expect(response.status).to eq(404)
    end

    it "is disabled together with the plugin" do
      SiteSetting.moaclab_tools_enabled = false
      get "/moaclab-typing/leaderboard.json", params: { duration: 30 }
      expect(response.status).to eq(404)
    end
  end

  describe "submitting runs" do
    it "requires login when guest runs are off" do
      SiteSetting.moaclab_typing_guest_runs_enabled = false
      post "/moaclab-typing/runs/start.json"
      expect(response.status).to eq(403)
      post "/moaclab-typing/runs.json", params: { duration: 30 }
      expect(response.status).to eq(403)
    end

    it "recomputes wpm and accuracy on the server and updates the best" do
      json = submit(user, correct: 300, keystrokes: 310, wpm: 999)
      expect(response.status).to eq(200)
      expect(json["run"]["wpm"]).to eq(120.0)
      expect(json["run"]["accuracy"]).to eq(96.77)
      expect(json["run"]["errors"]).to eq(10)
      expect(json["ranked"]).to eq(true)
      expect(json["best_updated"]).to eq(true)
      expect(json["rank"]).to eq(1)
      best = DiscourseMoaclabTools::TypingBest.find_by(user_id: user.id, duration: 30)
      expect(best.wpm.to_f).to eq(120.0)
    end

    it "keeps the better best when a slower run follows" do
      submit(user, correct: 300)
      json = submit(user, correct: 200)
      expect(json["best_updated"]).to eq(false)
      expect(json["previous_best"]).to eq(120.0)
      expect(DiscourseMoaclabTools::TypingBest.find_by(user_id: user.id, duration: 30).wpm.to_f).to eq(120.0)
    end

    it "rejects a missing or unknown token" do
      sign_in(user)
      post "/moaclab-typing/runs.json",
           params: { token: "0" * 32, duration: 30, wordlist: "random", language: "zh", correct_chars: 10, keystrokes: 10 }
      expect(response.status).to eq(422)
      expect(response.parsed_body["error"]).to eq("token")
    end

    it "accepts each token once" do
      token = start_token(user)
      submit(user, token: token)
      expect(response.status).to eq(200)
      submit(user, token: token)
      expect(response.status).to eq(422)
      expect(response.parsed_body["error"]).to eq("token")
    end

    it "rejects runs submitted sooner than their duration" do
      submit(user, duration: 60, wait: 30)
      expect(response.status).to eq(422)
      expect(response.parsed_body["error"]).to eq("too_fast")
    end

    it "rejects expired tokens" do
      submit(user, wait: 11.minutes.to_i)
      expect(response.status).to eq(422)
      expect(response.parsed_body["error"]).to eq("token")
    end

    it "rejects inconsistent counters" do
      submit(user, correct: 20, keystrokes: 10)
      expect(response.status).to eq(422)
      expect(response.parsed_body["error"]).to eq("counts")
    end

    it "rejects impossible key rates" do
      submit(user, duration: 15, correct: 400, keystrokes: 400)
      expect(response.status).to eq(422)
      expect(response.parsed_body["error"]).to eq("counts")
    end

    it "rejects unknown durations" do
      submit(user, duration: 45)
      expect(response.status).to eq(422)
      expect(response.parsed_body["error"]).to eq("duration")
    end

    it "stores but does not rank runs below the accuracy threshold" do
      json = submit(user, correct: 270, keystrokes: 310)
      expect(response.status).to eq(200)
      expect(json["ranked"]).to eq(false)
      expect(DiscourseMoaclabTools::TypingBest.where(user_id: user.id)).to be_empty
      expect(DiscourseMoaclabTools::TypingRun.where(user_id: user.id).count).to eq(1)
    end

    it "stores and flags runs above the wpm ceiling" do
      SiteSetting.moaclab_typing_max_wpm = 100
      json = submit(user, correct: 300)
      expect(json["flagged"]).to eq(true)
      expect(json["ranked"]).to eq(false)
    end

    it "only ranks the full Chinese word list without hard mode" do
      expect(submit(user, wordlist: "basic")["ranked"]).to eq(false)
      expect(submit(user, language: "en")["ranked"]).to eq(false)
      expect(submit(user, hard: true)["ranked"]).to eq(false)
      expect(DiscourseMoaclabTools::TypingBest.where(user_id: user.id)).to be_empty
    end

    it "computes raw speed from all keystrokes" do
      json = submit(user, correct: 300, keystrokes: 320)
      expect(json["run"]["raw"]).to eq(128.0)
      expect(json["run"]["consistency"]).to be_nil
    end

    it "computes consistency from per-second key counts" do
      json = submit(user, correct: 300, samples: [10] * 30)
      expect(response.status).to eq(200)
      expect(json["run"]["consistency"]).to eq(100.0)

      json = submit(user, correct: 300, samples: [5, 15] * 15)
      expect(json["run"]["consistency"]).to eq(50.1)
      expect(DiscourseMoaclabTools::TypingRun.order(:id).last.consistency.to_f).to eq(50.1)
    end

    it "rejects per-second key counts that do not match the run" do
      submit(user, correct: 300, samples: [10] * 29)
      expect(response.status).to eq(422)
      expect(response.parsed_body["error"]).to eq("samples")

      submit(user, correct: 300, samples: [11] * 30)
      expect(response.status).to eq(422)
      expect(response.parsed_body["error"]).to eq("samples")

      submit(user, correct: 300, samples: [0] * 24 + [50] * 6)
      expect(response.status).to eq(200)

      submit(user, correct: 300, samples: [0] * 24 + [51] + [50] * 4 + [49])
      expect(response.status).to eq(422)
      expect(response.parsed_body["error"]).to eq("samples")
    end

    it "rate limits non-staff users" do
      RateLimiter.enable
      SiteSetting.moaclab_typing_runs_per_day = 1
      submit(user)
      expect(response.status).to eq(200)
      submit(user)
      expect(response.status).to eq(429)
    ensure
      RateLimiter.disable
    end
  end

  describe "leaderboard" do
    before do
      submit(user, correct: 300) # 120
      submit(other, correct: 350) # 140
      submit(third, correct: 300) # 120, later than user
    end

    it "orders by wpm, then by who got there first" do
      Discourse.cache.clear
      get "/moaclab-typing/leaderboard.json", params: { duration: 30 }
      expect(response.status).to eq(200)
      rows = response.parsed_body["rows"]
      expect(rows.map { |row| row["username"] }).to eq([other.username, user.username, third.username])
      expect(rows.map { |row| row["rank"] }).to eq([1, 2, 3])
      expect(rows.first).not_to have_key("email")
      expect(rows.first["raw"]).to eq(140.0)
      expect(rows.first["consistency"]).to be_nil
    end

    it "shows the consistency of each best run" do
      submit(third, correct: 400, keystrokes: 400, samples: ([13] * 20) + ([14] * 10))
      Discourse.cache.clear
      get "/moaclab-typing/leaderboard.json", params: { duration: 30 }
      first = response.parsed_body["rows"].first
      expect(first["username"]).to eq(third.username)
      expect(first["raw"]).to eq(160.0)
      expect(first["consistency"]).to be > 90
    end

    it "is readable without login and reports the viewer's position when logged in" do
      reset!
      Discourse.cache.clear
      get "/moaclab-typing/leaderboard.json", params: { duration: 30 }
      expect(response.status).to eq(200)
      expect(response.parsed_body["me"]).to be_nil

      sign_in(third)
      get "/moaclab-typing/leaderboard.json", params: { duration: 30 }
      me = response.parsed_body["me"]
      expect(me["rank"]).to eq(3)
      expect(me["page"]).to eq(1)
      expect(me["gap_to_next"]).to eq(0.0)
    end

    it "no longer lets users leave the leaderboard" do
      other.custom_fields["moaclab_typing_hide_from_leaderboard"] = true
      other.save_custom_fields(true)
      sign_in(other)
      put "/moaclab-typing/preferences.json", params: { hide_from_leaderboard: true }
      expect(response.status).to eq(404)
      Discourse.cache.clear
      get "/moaclab-typing/leaderboard.json", params: { duration: 30 }
      expect(response.parsed_body["rows"].map { |row| row["username"] }).to include(other.username)
      expect(response.parsed_body["me"]["rank"]).to eq(1)
    end

    it "leaves out suspended and silenced users" do
      other.update!(suspended_till: 1.day.from_now, suspended_at: Time.zone.now)
      third.update!(silenced_till: 1.day.from_now)
      Discourse.cache.clear
      get "/moaclab-typing/leaderboard.json", params: { duration: 30 }
      expect(response.parsed_body["rows"].map { |row| row["username"] }).to eq([user.username])
    end

    it "validates the duration" do
      get "/moaclab-typing/leaderboard.json", params: { duration: 45 }
      expect(response.status).to eq(400)
    end

    it "reports rank changes on submit" do
      json = submit(third, correct: 400) # 160, now first
      expect(json["rank"]).to eq(1)
      expect(json["rank_delta"]).to eq(2)
    end
  end

  describe "guests" do
    it "ranks every guest together as one Guest row" do
      submit(user, correct: 300) # 120
      first = submit(nil, correct: 250) # 100
      expect(response.status).to eq(200)
      expect(first["ranked"]).to eq(true)
      expect(first["rank"]).to eq(2)

      second = submit(nil, correct: 350) # 140, another guest beats the shared best
      expect(second["best_updated"]).to eq(true)
      expect(second["previous_best"]).to eq(100.0)
      expect(second["rank"]).to eq(1)

      Discourse.cache.clear
      reset!
      get "/moaclab-typing/leaderboard.json", params: { duration: 30 }
      rows = response.parsed_body["rows"]
      expect(rows.length).to eq(2)
      expect(rows.first).to include("username" => "Guest", "guest" => true, "avatar_template" => nil, "wpm" => 140.0)
      expect(rows.second).to include("username" => user.username, "guest" => false)
      expect(response.parsed_body["me"]).to include("rank" => 1, "guest" => true)
      expect(DiscourseMoaclabTools::TypingBest.where(user_id: Discourse::SYSTEM_USER_ID, duration: 30).count).to eq(1)
    end

    it "keeps guest tokens apart from logged-in tokens" do
      token = start_token(user)
      reset!
      json = submit(nil, token: token)
      expect(response.status).to eq(422)
      expect(json["error"]).to eq("token")
    end

    it "does not give guests personal stats" do
      submit(nil, correct: 300)
      get "/moaclab-typing/stats.json"
      expect(response.status).to eq(403)
    end

    it "rate limits guests per IP address" do
      RateLimiter.enable
      SiteSetting.moaclab_typing_runs_per_day = 1
      reset!
      post "/moaclab-typing/runs/start.json"
      post "/moaclab-typing/runs/start.json"
      expect(response.status).to eq(200)
      post "/moaclab-typing/runs/start.json"
      expect(response.status).to eq(429)
    ensure
      RateLimiter.disable
    end
  end

  describe "personal stats" do
    it "requires login" do
      get "/moaclab-typing/stats.json"
      expect(response.status).to eq(403)
    end

    it "summarises only the user's own runs" do
      submit(user, correct: 300)
      submit(user, duration: 15, correct: 200)
      submit(other, correct: 350)
      sign_in(user)
      get "/moaclab-typing/stats.json", params: { duration: 30 }
      json = response.parsed_body
      expect(response.status).to eq(200)
      expect(json["totals"]["runs"]).to eq(2)
      expect(json["totals"]["seconds"]).to eq(45)
      expect(json["bests"]["30"]["wpm"]).to eq(120.0)
      expect(json["bests"]["30"]["raw"]).to eq(120.0)
      expect(json["bests"]["15"]["wpm"]).to eq(160.0)
      expect(json["bests"]["60"]).to be_nil
      expect(json["trend"]["runs"].length).to eq(1)
      expect(json["recent"]["runs"].length).to eq(2)
      expect(json["recent"]["runs"].first).to include("raw", "consistency")
      expect(json["ranks"]["30"]["rank"]).to eq(2)
      expect(json).not_to have_key("hidden_from_leaderboard")
    end
  end

  describe "admin removal" do
    it "only lets admins delete a run and rebuilds the best" do
      submit(user, correct: 300)
      submit(user, correct: 250)
      fast = DiscourseMoaclabTools::TypingRun.where(user_id: user.id).order(wpm: :desc).first

      sign_in(other)
      delete "/moaclab-typing/admin/runs/#{fast.id}.json"
      expect(response.status).to eq(403)

      sign_in(admin)
      delete "/moaclab-typing/admin/runs/#{fast.id}.json"
      expect(response.status).to eq(200)
      expect(DiscourseMoaclabTools::TypingBest.find_by(user_id: user.id, duration: 30).wpm.to_f).to eq(100.0)
    end
  end

  it "removes a user's runs with the user" do
    submit(user, correct: 300)
    UserDestroyer.new(admin).destroy(user)
    expect(DiscourseMoaclabTools::TypingRun.where(user_id: user.id)).to be_empty
    expect(DiscourseMoaclabTools::TypingBest.where(user_id: user.id)).to be_empty
  end
end
