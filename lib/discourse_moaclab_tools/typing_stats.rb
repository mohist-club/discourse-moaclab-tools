# frozen_string_literal: true

module DiscourseMoaclabTools
  class TypingRun < ::ActiveRecord::Base
    self.table_name = "moaclab_typing_runs"
    belongs_to :user
  end

  class TypingBest < ::ActiveRecord::Base
    self.table_name = "moaclab_typing_bests"
    belongs_to :user
    belongs_to :run, class_name: "DiscourseMoaclabTools::TypingRun"
  end

  # Scores, validates and ranks Typing runs. WPM, raw speed, accuracy and
  # consistency are always computed here from the counters; scores sent by the
  # browser are never trusted.
  module TypingStats
    DURATIONS = [15, 30, 60, 90].freeze
    WORDLISTS = %w[random basic life craft].freeze
    LANGUAGES = %w[zh en].freeze
    RANKED_WORDLIST = "random"
    RANKED_LANGUAGE = "zh"
    # Every visitor who is not logged in plays as one shared "Guest": their
    # runs are stored under the system user and shown as a single row.
    GUEST_USER_ID = Discourse::SYSTEM_USER_ID
    GUEST_NAME = "Guest"
    PAGE_SIZE = 50
    RUNS_PAGE_SIZE = 20
    TOKEN_TTL = 10.minutes
    # Network latency between the first keystroke and the start request.
    START_TOLERANCE = 2.seconds
    # Nobody sustains more than this many key presses per second.
    MAX_KEYS_PER_SECOND = 25
    # A single second can spike above the average limit (key auto-repeat).
    MAX_KEYS_IN_ONE_SECOND = 50
    CACHE_TTL = 5.minutes
    CACHE_VERSION = 3

    class InvalidRun < StandardError
    end

    def self.enabled?
      SiteSetting.moaclab_tools_enabled && SiteSetting.moaclab_typing_stats_enabled
    end

    def self.guests_enabled?
      SiteSetting.moaclab_typing_guest_runs_enabled
    end

    # The account a run is stored under: the user, or the shared guest.
    def self.owner_for(user)
      user || Discourse.system_user
    end

    def self.guest?(user_id)
      user_id == GUEST_USER_ID
    end

    # --- start tokens -------------------------------------------------------

    def self.token_key(user_id, token)
      "moaclab_typing_start:#{user_id}:#{token}"
    end

    def self.issue_token(user)
      token = SecureRandom.hex(16)
      Discourse.redis.setex(token_key(owner_for(user).id, token), TOKEN_TTL.to_i, Time.zone.now.to_f.to_s)
      token
    end

    # Returns the time the token was issued and makes it unusable.
    def self.consume_token(user, token)
      raise InvalidRun, "token" if !token.to_s.match?(/\A[a-f0-9]{32}\z/)

      key = token_key(owner_for(user).id, token)
      issued = Discourse.redis.get(key)
      Discourse.redis.del(key)
      raise InvalidRun, "token" if issued.blank?

      issued_at = Time.zone.at(issued.to_f)
      raise InvalidRun, "token" if Time.zone.now - issued_at > TOKEN_TTL

      issued_at
    end

    # --- submitting ---------------------------------------------------------

    def self.record!(user, params)
      user = owner_for(user)
      duration = params[:duration].to_i
      raise InvalidRun, "duration" if !DURATIONS.include?(duration)

      wordlist = params[:wordlist].to_s
      language = params[:language].to_s
      raise InvalidRun, "wordlist" if !WORDLISTS.include?(wordlist)
      raise InvalidRun, "language" if !LANGUAGES.include?(language)
      hard = ActiveModel::Type::Boolean.new.cast(params[:hard]) || false

      correct = Integer(params[:correct_chars].to_s, exception: false)
      keystrokes = Integer(params[:keystrokes].to_s, exception: false)
      streak = Integer((params[:best_streak].presence || 0).to_s, exception: false)
      raise InvalidRun, "counts" if correct.nil? || keystrokes.nil? || streak.nil?
      raise InvalidRun, "counts" if correct.negative? || streak.negative? || keystrokes <= 0
      raise InvalidRun, "counts" if correct > keystrokes || streak > correct
      raise InvalidRun, "counts" if keystrokes > duration * MAX_KEYS_PER_SECOND

      samples = parse_samples(params[:samples], duration, keystrokes)

      started_at = consume_token(user, params[:token])
      raise InvalidRun, "too_fast" if Time.zone.now - started_at < duration.seconds - START_TOLERANCE

      wpm = (correct / 5.0 / (duration / 60.0)).round(2)
      accuracy = (correct * 100.0 / keystrokes).round(2)
      flagged = wpm > SiteSetting.moaclab_typing_max_wpm
      ranked =
        !flagged && !hard && wordlist == RANKED_WORDLIST && language == RANKED_LANGUAGE &&
          accuracy >= SiteSetting.moaclab_typing_min_accuracy

      previous_rank = ranked ? rank_for(user, duration) : nil
      previous_best = TypingBest.find_by(user_id: user.id, duration: duration)&.wpm&.to_f

      run =
        TypingRun.create!(
          user_id: user.id,
          duration: duration,
          wordlist: wordlist,
          language: language,
          hard: hard,
          correct_chars: correct,
          keystrokes: keystrokes,
          errors_count: keystrokes - correct,
          best_streak: streak,
          wpm: wpm,
          accuracy: accuracy,
          consistency: samples && consistency(samples),
          ranked: ranked,
          flagged: flagged,
          created_at: Time.zone.now,
        )

      best_updated = ranked && update_best!(user, run)
      rank = ranked || previous_best ? rank_for(user, duration) : nil

      {
        run: serialize_run(run),
        ranked: ranked,
        flagged: flagged,
        best_updated: best_updated,
        previous_best: previous_best,
        rank: rank&.dig(:rank),
        rank_delta: previous_rank && rank ? previous_rank[:rank] - rank[:rank] : nil,
        gap_to_next: rank&.dig(:gap_to_next),
      }
    end

    # Per-second key counts, one per second of the run. Optional so that a
    # cached older component can still submit; when sent it must add up.
    def self.parse_samples(raw, duration, keystrokes)
      return nil if raw.blank?
      raise InvalidRun, "samples" if !raw.is_a?(Array) || raw.length != duration

      samples = raw.map { |value| Integer(value.to_s, exception: false) }
      raise InvalidRun, "samples" if samples.any? { |value| value.nil? || value.negative? || value > MAX_KEYS_IN_ONE_SECOND }
      raise InvalidRun, "samples" if samples.sum != keystrokes

      samples
    end

    # Monkeytype-style consistency: the coefficient of variation of per-second
    # speed mapped onto 0..100, where a perfectly even pace scores 100.
    def self.consistency(samples)
      mean = samples.sum.to_f / samples.length
      return 0.0 if mean.zero?

      variance = samples.sum { |value| (value - mean)**2 } / samples.length
      cov = Math.sqrt(variance) / mean
      (100 * (1 - Math.tanh(cov + (cov**3) / 3 + (cov**5) / 5))).round(2)
    end

    def self.raw_wpm(keystrokes, duration)
      (keystrokes / 5.0 / (duration / 60.0)).round(2)
    end

    def self.update_best!(user, run, retried: false)
      update_best_once!(user, run)
    rescue ActiveRecord::RecordNotUnique
      # Two first runs for the same duration raced to insert; the row exists now.
      raise if retried
      update_best!(user, run, retried: true)
    end

    def self.update_best_once!(user, run)
      TypingBest.transaction do
        best = TypingBest.lock.find_by(user_id: user.id, duration: run.duration)
        if best && best.wpm >= run.wpm
          false
        else
          best ||= TypingBest.new(user_id: user.id, duration: run.duration)
          best.update!(wpm: run.wpm, accuracy: run.accuracy, run_id: run.id, achieved_at: run.created_at)
          true
        end
      end
    end

    # Rebuilds a user's best for one duration from their remaining ranked runs.
    def self.recompute_best!(user_id, duration)
      run = TypingRun.where(user_id: user_id, duration: duration, ranked: true).order(wpm: :desc, created_at: :asc).first
      TypingBest.where(user_id: user_id, duration: duration).delete_all
      return if run.nil?

      TypingBest.create!(
        user_id: user_id,
        duration: duration,
        wpm: run.wpm,
        accuracy: run.accuracy,
        run_id: run.id,
        achieved_at: run.created_at,
      )
    end

    # --- leaderboard --------------------------------------------------------

    def self.visible_bests(duration)
      now = Time.zone.now
      TypingBest
        .joins(:user)
        .where(duration: duration)
        .where("users.id > 0 OR users.id = ?", GUEST_USER_ID)
        .where(users: { staged: false, active: true })
        .where("users.suspended_till IS NULL OR users.suspended_till < ?", now)
        .where("users.silenced_till IS NULL OR users.silenced_till < ?", now)
    end

    def self.ordered(scope)
      scope.order(wpm: :desc, achieved_at: :asc, user_id: :asc)
    end

    # The user's (or, for nil, the guest's) live position; nil when there is
    # no visible best.
    def self.rank_for(user, duration)
      user = owner_for(user)
      scope = visible_bests(duration)
      best = scope.find_by(user_id: user.id)
      return nil if best.nil?

      ahead =
        scope.where(
          "moaclab_typing_bests.wpm > :wpm OR (moaclab_typing_bests.wpm = :wpm AND (moaclab_typing_bests.achieved_at < :at OR (moaclab_typing_bests.achieved_at = :at AND moaclab_typing_bests.user_id < :uid)))",
          wpm: best.wpm,
          at: best.achieved_at,
          uid: user.id,
        )
      rank = ahead.count + 1
      next_wpm = ordered(ahead).last&.wpm
      total = scope.count
      {
        rank: rank,
        page: ((rank - 1) / PAGE_SIZE) + 1,
        wpm: best.wpm.to_f,
        total: total,
        top_percent: total.positive? ? (rank * 100.0 / total).ceil : nil,
        gap_to_next: next_wpm ? (next_wpm - best.wpm).to_f.round(2) : nil,
      }
    end

    def self.leaderboard(duration, page)
      page = [page.to_i, 1].max
      cached =
        Discourse
          .cache
          .fetch("moaclab_typing_leaderboard:v#{CACHE_VERSION}:#{duration}:#{page}", expires_in: CACHE_TTL) do
            scope = visible_bests(duration)
            rows =
              ordered(scope)
                .includes(:user, :run)
                .offset((page - 1) * PAGE_SIZE)
                .limit(PAGE_SIZE)
                .each_with_index
                .map do |best, index|
                  guest = guest?(best.user_id)
                  {
                    rank: (page - 1) * PAGE_SIZE + index + 1,
                    guest: guest,
                    username: guest ? GUEST_NAME : best.user.username,
                    avatar_template: guest ? nil : best.user.avatar_template,
                    title: guest ? nil : best.user.title.presence,
                    wpm: best.wpm.to_f,
                    accuracy: best.accuracy.to_f,
                    raw: best.run && raw_wpm(best.run.keystrokes, best.run.duration),
                    consistency: best.run&.consistency&.to_f,
                    achieved_at: best.achieved_at.iso8601,
                  }
                end
            { rows: rows, total: scope.count, updated_at: Time.zone.now.iso8601 }
          end
      cached.merge(duration: duration, page: page, page_size: PAGE_SIZE)
    end

    # --- personal stats -----------------------------------------------------

    def self.serialize_run(run)
      {
        id: run.id,
        duration: run.duration,
        wordlist: run.wordlist,
        language: run.language,
        hard: run.hard,
        wpm: run.wpm.to_f,
        accuracy: run.accuracy.to_f,
        raw: raw_wpm(run.keystrokes, run.duration),
        consistency: run.consistency&.to_f,
        errors: run.errors_count,
        best_streak: run.best_streak,
        ranked: run.ranked,
        created_at: run.created_at.iso8601,
      }
    end

    def self.stats(user, params)
      runs = TypingRun.where(user_id: user.id)
      zone = ActiveSupport::TimeZone[user.user_option&.timezone.to_s] || Time.zone
      today = Time.zone.now.in_time_zone(zone).to_date
      trend_duration = DURATIONS.include?(params[:duration].to_i) ? params[:duration].to_i : 30
      page = [params[:page].to_i, 1].max

      day_counts =
        runs
          .where("created_at >= ?", (today - 182).in_time_zone(zone))
          .pluck(:created_at)
          .map { |at| at.in_time_zone(zone).to_date }
          .tally
      streak = 0
      day = day_counts.key?(today) ? today : today - 1
      while day_counts.key?(day)
        streak += 1
        day -= 1
      end

      bests =
        DURATIONS.to_h do |duration|
          run = runs.where(duration: duration).order(wpm: :desc, created_at: :asc).first
          [
            duration,
            run && {
              wpm: run.wpm.to_f,
              accuracy: run.accuracy.to_f,
              raw: raw_wpm(run.keystrokes, run.duration),
              consistency: run.consistency&.to_f,
              created_at: run.created_at.iso8601,
            },
          ]
        end

      {
        totals: {
          runs: runs.count,
          seconds: runs.sum(:duration),
          streak_days: streak,
          average_accuracy: runs.average(:accuracy)&.to_f&.round(1),
        },
        bests: bests,
        ranks: DURATIONS.to_h { |duration| [duration, rank_for(user, duration)&.slice(:rank, :page, :top_percent)] },
        trend: {
          duration: trend_duration,
          runs:
            runs
              .where(duration: trend_duration)
              .order(created_at: :desc)
              .limit(30)
              .map { |run| { wpm: run.wpm.to_f, accuracy: run.accuracy.to_f, created_at: run.created_at.iso8601 } }
              .reverse,
        },
        calendar: day_counts.sort.map { |date, count| { date: date.iso8601, runs: count } },
        recent: {
          page: page,
          runs:
            runs.order(created_at: :desc).offset((page - 1) * RUNS_PAGE_SIZE).limit(RUNS_PAGE_SIZE).map { |run| serialize_run(run) },
          more: runs.count > page * RUNS_PAGE_SIZE,
        },
      }
    end
  end
end
