class Team < ApplicationRecord
  self.table_name = 'teams'

  has_many :players, dependent: :nullify
  has_many :player_game_stats, dependent: :destroy
  has_many :blue_games, class_name: 'Game', foreign_key: 'blue_team_id', dependent: :destroy
  has_many :red_games, class_name: 'Game', foreign_key: 'red_team_id', dependent: :destroy

  validates :name, presence: true, uniqueness: true
  validates :acronym, presence: true
end
