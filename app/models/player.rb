class Player < ApplicationRecord
  self.table_name = 'players'

  belongs_to :team
  has_many :player_game_stats, dependent: :destroy

  validates :summoner_name, presence: true, uniqueness: true
  validates :role, presence: true
end
