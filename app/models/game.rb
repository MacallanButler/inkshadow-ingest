class Game < ApplicationRecord
  self.table_name = 'games'

  belongs_to :tournament
  belongs_to :patch
  belongs_to :blue_team, class_name: 'Team', foreign_key: 'blue_team_id'
  belongs_to :red_team, class_name: 'Team', foreign_key: 'red_team_id'
  has_many :player_game_stats, dependent: :destroy

  validates :external_id, presence: true, uniqueness: true
  validates :winner_side, presence: true, inclusion: { in: %w[blue red] }
end
