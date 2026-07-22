class PlayerGameStat < ApplicationRecord
  self.table_name = 'player_game_stats'

  belongs_to :game
  belongs_to :player
  belongs_to :team

  validates :side, presence: true, inclusion: { in: %w[blue red] }
  validates :champion, presence: true
  validates :result, presence: true, inclusion: { in: %w[win loss] }
end
