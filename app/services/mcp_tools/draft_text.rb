module McpTools
  class DraftText
    INJURIES = 'Injuries and suspensions are not known here: look up current team news before proposing a lineup, ' \
               'or tell the user to check them.'.freeze

    def self.team_name(team)
      team.human_name.presence || team.name
    end

    def self.deadline(tour, user)
      time = tour.tournament_round.deadline
      return 'deadline not set' unless time

      "deadline #{user.local_time(time, MyLineups::TIME_FORMAT)} (#{user.iana_time_zone})"
    end

    def self.team_line(team, tour, user)
      "Team: #{team_name(team)} (team_id #{team.id}) | tour_id #{tour.id} | #{team.league.division_with_name} | " \
        "round #{tour.number} | #{deadline(tour, user)}"
    end

    def initialize(draft, user)
      @draft = draft
      @user = user
    end

    def lines
      [
        self.class.team_line(draft.team, draft.tour, user),
        "Module: #{draft.team_module.name}",
        'Main:', *draft.main_slots.map { |placement| main_line(placement) },
        'Bench:', *draft.bench_players.map.with_index(1) { |player, index| "#{index}. #{label(player)}" }
      ]
    end

    private

    attr_reader :draft, :user

    def main_line(placement)
      slot = placement.slot
      line = "- #{slot.number} #{Slot.label(slot.positions, italian: user.ital_pos_naming)} #{label(placement.player)}"

      placement.malus.to_f.positive? ? "#{line} | malus #{placement.malus}" : line
    end

    def label(player)
      "#{player.full_name} (#{player.club.name})"
    end
  end
end
