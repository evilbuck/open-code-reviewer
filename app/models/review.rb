class Review < ApplicationRecord
  class AlreadyTerminal < StandardError; end

  belongs_to :repository

  validates :pr_number, presence: true, numericality: { only_integer: true, greater_than: 0 }
  validates :pr_url, :head_sha, presence: true
  validates :status, inclusion: { in: %w[pending running succeeded failed] }

  scope :recent, -> { order(created_at: :desc) }
  scope :running, -> { where(status: "running") }
  scope :succeeded, -> { where(status: "succeeded") }
  scope :failed, -> { where(status: "failed") }

  def duration_ms
    started_at && finished_at ? ((finished_at - started_at) * 1000).to_i : nil
  end

  def running?
    status == "running"
  end

  def succeeded?
    status == "succeeded"
  end

  def failed?
    status == "failed"
  end

  def mark_running!
    if succeeded? || failed?
      raise AlreadyTerminal, "Cannot transition review #{id} to running (already terminal: #{status})"
    end

    self.status = "running"
    self.started_at = Time.current
    save!
  end

  def mark_succeeded!
    self.status = "succeeded"
    self.finished_at = Time.current
    save!
  end

  def mark_failed!(error)
    self.status = "failed"
    self.error_message = error.message.to_s.first(2000)
    self.finished_at = Time.current
    save!
  end
end
