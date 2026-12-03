# frozen_string_literal: true

module DiscourseMoaclabTools
  class TypingController < ::ApplicationController
    requires_plugin "discourse-moaclab-tools"

    before_action :ensure_stats_enabled
    before_action :ensure_logged_in, only: %i[stats destroy_run]
    before_action :ensure_guest_runs_allowed, only: %i[start create]
    before_action :ensure_admin_user, only: [:destroy_run]

    rescue_from TypingStats::InvalidRun do |error|
      render json: { ok: false, error: error.message }, status: 422
    end

    def start
      rate_limit!("moaclab-typing-start", SiteSetting.moaclab_typing_runs_per_day * 2)
      render json: { ok: true, token: TypingStats.issue_token(current_user) }
    end

    def create
      rate_limit!("moaclab-typing-run", SiteSetting.moaclab_typing_runs_per_day)
      render json: { ok: true }.merge(TypingStats.record!(current_user, params))
    end

    def leaderboard
      duration = params[:duration].to_i
      raise Discourse::InvalidParameters.new(:duration) if !TypingStats::DURATIONS.include?(duration)

      response.headers["Cache-Control"] = "private, no-store"
      result = TypingStats.leaderboard(duration, params[:page])
      result[:me] =
        if current_user || TypingStats.guests_enabled?
          TypingStats.rank_for(current_user, duration)&.merge(guest: current_user.nil?)
        end
      render json: result
    end

    def stats
      response.headers["Cache-Control"] = "private, no-store"
      render json: TypingStats.stats(current_user, params)
    end

    def destroy_run
      run = TypingRun.find_by(id: params[:id].to_i)
      raise Discourse::NotFound if run.nil?

      TypingRun.transaction do
        run.destroy!
        TypingStats.recompute_best!(run.user_id, run.duration)
      end
      render json: { ok: true }
    end

    private

    def ensure_stats_enabled
      raise Discourse::NotFound if !TypingStats.enabled?
    end

    def ensure_guest_runs_allowed
      raise Discourse::NotLoggedIn if current_user.nil? && !TypingStats.guests_enabled?
    end

    def ensure_admin_user
      raise Discourse::InvalidAccess if !current_user&.admin?
    end

    # Guests share one identity, so they are limited per IP address instead.
    def rate_limit!(key, limit)
      return if current_user&.staff?

      if current_user
        RateLimiter.new(current_user, key, limit, 1.day).performed!
      else
        RateLimiter.new(nil, "#{key}-guest-#{request.remote_ip}", limit, 1.day).performed!
      end
    end
  end
end
