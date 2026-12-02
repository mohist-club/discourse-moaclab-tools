# frozen_string_literal: true

module DiscourseMoaclabTools
  class TypingController < ::ApplicationController
    requires_plugin "discourse-moaclab-tools"

    before_action :ensure_stats_enabled
    before_action :ensure_logged_in, except: [:leaderboard]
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
      result[:me] = current_user && TypingStats.rank_for(current_user, duration)
      render json: result
    end

    def stats
      response.headers["Cache-Control"] = "private, no-store"
      render json: TypingStats.stats(current_user, params)
    end

    def preferences
      hide = ActiveModel::Type::Boolean.new.cast(params.require(:hide_from_leaderboard))
      current_user.custom_fields[TypingStats::HIDE_FIELD] = hide
      current_user.save_custom_fields(true)
      render json: { ok: true, hidden_from_leaderboard: hide }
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

    def ensure_admin_user
      raise Discourse::InvalidAccess if !current_user&.admin?
    end

    def rate_limit!(key, limit)
      return if current_user.staff?

      RateLimiter.new(current_user, key, limit, 1.day).performed!
    end
  end
end
