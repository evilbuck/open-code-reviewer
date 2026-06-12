module Harness
  class RunsController < ApplicationController
    def index
      @runs = Harness::Run.recent.limit(50)
      respond_to do |format|
        format.html
        format.json { render json: @runs.map { |r| serialize(r) } }
      end
    end

    def show
      @run = Harness::Run.find(params[:id])
      @steps = @run.steps.order(:position)
      respond_to do |format|
        format.html
        format.json { render json: serialize(@run, include_steps: true) }
      end
    end

    private

    def serialize(run, include_steps: false)
      payload = {
        id: run.id,
        workflow_slug: run.workflow_slug,
        status: run.status,
        started_at: run.started_at,
        finished_at: run.finished_at,
        duration_ms: run.duration_ms,
        total_cost_usd: run.total_cost_usd,
        total_tokens: run.total_tokens,
        error_class: run.error_class,
        error_message: run.error_message,
        created_at: run.created_at
      }
      if include_steps
        payload[:steps] = run.steps.order(:position).map do |s|
          {
            id: s.id,
            name: s.name,
            position: s.position,
            predecessor_ids: s.predecessor_ids,
            prompt_slug: s.prompt_slug,
            prompt_version: s.prompt_version,
            model: s.model,
            prompt_tokens: s.prompt_tokens,
            completion_tokens: s.completion_tokens,
            cost_usd: s.cost_usd&.to_f,
            latency_ms: s.latency_ms,
            error_class: s.error_class,
            error_message: s.error_message,
            output: s.output
          }
        end
      end
      payload
    end
  end
end
