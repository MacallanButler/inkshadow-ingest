class Patch < ApplicationRecord
  self.table_name = 'patches'

  has_many :games, dependent: :nullify

  validates :version, presence: true, uniqueness: true
end
