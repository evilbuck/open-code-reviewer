class Repository < ApplicationRecord
  validates :owner, presence: true
  validates :name, presence: true
  validates :owner, uniqueness: { scope: :name }

  has_many :reviews, dependent: :destroy

  scope :ordered, -> { order(:owner, :name) }

  def full_name
    "#{owner}/#{name}"
  end
end
