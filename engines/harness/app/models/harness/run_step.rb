module Harness
  class RunStep < ApplicationRecord
    self.table_name = "harness_run_steps"

    belongs_to :run, class_name: "Harness::Run", foreign_key: :run_id, inverse_of: :steps

    validates :name, presence: true
    validates :position, presence: true, numericality: { only_integer: true, greater_than_or_equal_to: 0 }
    validates :prompt_slug, presence: true
    validates :prompt_version, presence: true, numericality: { only_integer: true, greater_than: 0 }
    validates :model, presence: true
    validates :position, uniqueness: { scope: :run_id }

    def to_s
      "#{name}@#{model}@v#{prompt_version}"
    end
  end
end
