module Tours
  class Fixtures < ApplicationService
    def initialize(tour)
      @tour = tour
    end

    def call
      tour.national? ? round.ordered_national_matches : round.ordered_tournament_matches
    end

    private

    attr_reader :tour

    def round
      @round ||= tour.tournament_round
    end
  end
end
