class Tournament < ApplicationRecord
  self.table_name = 'tournaments'

  has_many :games, dependent: :destroy

  validates :name, presence: true
  validates :region, presence: true
  validates :year, presence: true
  validates :split, presence: true
end
