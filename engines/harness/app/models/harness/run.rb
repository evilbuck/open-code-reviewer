module Harness
  class Run < ApplicationRecord
    self.table_name = "harness_runs"

    STATUSES = %w[pending running succeeded failed].freeze

    has_many :steps, class_name: "Harness::RunStep", foreign_key: :run_id, dependent: :destroy, inverse_of: :run

    validates :workflow_slug, presence: true
    validates :status, inclusion: { in: STATUSES }

    scope :recent, -> { order(created_at: :desc) }
    scope :succeeded, -> { where(status: "succeeded") }
    scope :failed, -> { where(status: "failed") }
    scope :running, -> { where(status: "running") }

    def succeeded?
      status == "succeeded"
    end

    def failed?
      status == "failed"
    end

    def duration_ms
      return nil unless started_at && finished_at
      ((finished_at - started_at) * 1000).round
    end

    def total_cost_usd
      steps.sum("COALESCE(cost_usd, 0)").to_f.round(6)
    end

    def total_tokens
      steps.sum("(COALESCE(prompt_tokens, 0) + COALESCE(completion_tokens, 0))").to_i
    end
  end
end
