class Repository < ApplicationRecord
  belongs_to :user, optional: true

  has_many :reviews, dependent: :destroy

  validates :owner, presence: true
  validates :name,  presence: true

  scope :ordered, -> { order(:owner, :name) }
  scope :for_user, ->(u) { u ? where(user_id: u.id) : none }

  def full_name
    "#{owner}/#{name}"
  end
end
