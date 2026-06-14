# frozen_string_literal: true

# Workflow definitions for the host app. The harness's Workflow.define
# class-level DSL records them in Harness::Workflow.registry.
Rails.application.config.after_initialize do
  Harness::Workflow.define :review_diff do
    step :summarize,
         uses: "review.summary",
         model: "minimax/MiniMax-M3"

    step :verdict,
         uses: "review.code_review",
         model: "minimax/MiniMax-M3",
         with: ->(ctx) { ctx.input.merge(summary: ctx[:summarize].output) }
  end
end
