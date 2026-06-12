module Harness
  class PromptVersion < ApplicationRecord
    self.table_name = "harness_prompt_versions"

    FORMATS = %w[text structured].freeze

    validates :slug, presence: true
    validates :version, presence: true, numericality: { only_integer: true, greater_than: 0 }
    validates :body, presence: true
    validates :format, inclusion: { in: FORMATS }
    validates :version, uniqueness: { scope: :slug }

    scope :active, -> { where("expires_at IS NULL OR expires_at > ?", Time.current) }
    scope :expired, -> { where("expires_at IS NOT NULL AND expires_at <= ?", Time.current) }

    def expired?
      expires_at.present? && expires_at <= Time.current
    end

    def to_s
      "#{slug}@v#{version}"
    end
  end
end
