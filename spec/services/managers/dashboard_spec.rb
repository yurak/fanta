# frozen_string_literal: true

require 'rails_helper'

RSpec.describe Managers::Dashboard do
  subject(:rows) { described_class.call(user) }

  let(:user) { create(:user) }
  let(:league) { create(:active_league) }
  let!(:team) { create(:team, user: user, league: league) }

  def round(deadline)
    create(:tournament_round, tournament: league.tournament, deadline: deadline)
  end

  describe 'which leagues are listed' do
    it 'returns a row for an active league' do
      expect(rows.map(&:league)).to eq([league])
    end

    it 'carries the team of that league' do
      expect(rows.first.team).to eq(team)
    end

    it 'skips an archived league' do
      create(:team, user: user, league: create(:archived_league))

      expect(rows.map(&:league)).to eq([league])
    end

    it 'skips a league that is still initial' do
      create(:team, user: user, league: create(:league))

      expect(rows.map(&:league)).to eq([league])
    end

    # A team without a league is a pending join, not a league the manager plays in.
    it 'skips a team with no league' do
      create(:team, user: user, league: nil)

      expect(rows.size).to eq(1)
    end

    it 'skips another manager league' do
      create(:team, user: create(:user), league: create(:active_league))

      expect(rows.map(&:league)).to eq([league])
    end
  end

  describe 'ordering' do
    let(:later_league) { create(:active_league) }
    let(:undated_league) { create(:active_league) }

    before do
      create(:team, user: user, league: later_league)
      create(:team, user: user, league: undated_league)

      create(:set_lineup_tour, league: league, tournament_round: round(3.hours.from_now))
      create(:set_lineup_tour, league: later_league,
                               tournament_round: create(:tournament_round, tournament: later_league.tournament,
                                                                           deadline: 5.days.from_now))
    end

    it 'puts the nearest deadline first and the league with no tour last' do
      expect(rows.map(&:league)).to eq([league, later_league, undated_league])
    end

    # An auction is the other thing a manager can be late for, and it keeps its own calendar: this
    # league's lineup is not due for five days, but its sales close within the hour.
    it 'places a row by the sooner of its tour and its auction' do
      create(:auction, league: later_league, number: 2, status: :sales, deadline: 1.hour.from_now)

      expect(rows.map(&:league)).to eq([later_league, league, undated_league])
    end

    # A locked tour has the earliest deadline of the three — it is already in the past — but there
    # is nothing left to do about it, so it must not sit above a lineup that is still due.
    context 'with a league whose tour is already in play' do
      let(:in_play) { create(:active_league) }

      before do
        create(:team, user: user, league: in_play)
        create(:locked_tour, league: in_play, tournament_round: in_play_round)
      end

      def in_play_round
        create(:tournament_round, tournament: in_play.tournament, deadline: 2.hours.ago)
      end

      it 'sorts it below a tour the manager can still set' do
        expect(rows.map(&:league)).to eq([league, later_league, in_play, undated_league])
      end
    end

    context 'with a league whose tour is played out' do
      let(:played_out) { create(:active_league) }

      def played_out_round(deadline)
        create(:tournament_round, tournament: played_out.tournament, deadline: deadline)
      end

      before do
        create(:team, user: user, league: played_out)
        create(:closed_tour, league: played_out, tournament_round: played_out_round(2.days.ago))
      end

      it 'sorts it below the dated leagues while nothing of its own is open' do
        expect(rows.map(&:league)).to eq([league, later_league, played_out, undated_league])
      end

      it 'lifts it by its auction deadline once sales are running' do
        create(:auction, league: played_out, number: 2, status: :sales, deadline: 1.hour.from_now)

        expect(rows.map(&:league)).to eq([played_out, league, later_league, undated_league])
      end

      # Between blind-bid stages the auction is running but nothing is open, so the row clears the
      # played-out leagues without displacing a deadline somebody actually has to meet.
      def league_with_nothing_open
        other = create(:active_league)
        create(:team, user: user, league: other)
        create(:closed_tour, league: other,
                             tournament_round: create(:tournament_round, tournament: other.tournament,
                                                                         deadline: 3.days.ago))
        other
      end

      def blind_bids_between_stages
        auction = create(:auction, league: played_out, number: 2, status: :blind_bids, deadline: 2.days.ago)
        create(:closed_auction_round, auction: auction, number: 1, deadline: 1.day.ago)
      end

      it 'parks it behind the dated rows but above a league with nothing open' do
        other = league_with_nothing_open
        blind_bids_between_stages

        expect(rows.map(&:league)).to eq([league, later_league, played_out, other, undated_league])
      end
    end
  end

  describe 'the nearest tour' do
    it 'is nil when the league has no tours' do
      expect(rows.first).to have_attributes(tour: nil, tour_state: nil, tour_deadline: nil)
    end

    it 'is :open while the lineup can be set' do
      tour = create(:set_lineup_tour, league: league, tournament_round: round(3.hours.from_now))

      expect(rows.first).to have_attributes(tour: tour, tour_state: :open)
    end

    it 'carries the deadline from the tournament round' do
      deadline = 3.hours.from_now
      create(:set_lineup_tour, league: league, tournament_round: round(deadline))

      expect(rows.first.tour_deadline).to be_within(1.second).of(deadline)
    end

    it 'is :in_play for a locked tour' do
      create(:locked_tour, league: league, tournament_round: round(1.hour.ago))

      expect(rows.first.tour_state).to eq(:in_play)
    end

    # A rescheduled tour stays postponed and is never re-locked, so it counts as in play too.
    it 'is :in_play for a postponed tour' do
      create(:postponed_tour, league: league, tournament_round: round(1.hour.ago))

      expect(rows.first.tour_state).to eq(:in_play)
    end

    it 'is :upcoming for a tour that is not open yet' do
      create(:tour, league: league, tournament_round: round(5.days.from_now))

      expect(rows.first.tour_state).to eq(:upcoming)
    end

    it 'is :finished when every tour is closed' do
      create(:closed_tour, league: league, tournament_round: round(5.days.ago))

      expect(rows.first.tour_state).to eq(:finished)
    end

    it 'prefers the open tour over one already locked' do
      create(:locked_tour, league: league, tournament_round: round(1.hour.ago))
      open_tour = create(:set_lineup_tour, league: league, tournament_round: round(3.hours.from_now))

      expect(rows.first.tour).to eq(open_tour)
    end
  end

  describe 'lineup_set' do
    let!(:tour) { create(:set_lineup_tour, league: league, tournament_round: round(3.hours.from_now)) }

    it 'is false with no lineup' do
      expect(rows.first.lineup_set).to be(false)
    end

    it 'is true once a lineup exists' do
      create(:lineup, tour: tour, team: team)

      expect(rows.first.lineup_set).to be(true)
    end

    # The dashboard answers "is there a lineup", not "did you build it yourself".
    it 'is true for an auto-cloned lineup' do
      create(:lineup, tour: tour, team: team, creation_type: :auto_cloned)

      expect(rows.first.lineup_set).to be(true)
    end

    it 'ignores a lineup another team set for the same tour' do
      create(:lineup, tour: tour, team: create(:team, league: league))

      expect(rows.first.lineup_set).to be(false)
    end
  end

  describe 'the next auction' do
    it 'is nil when the league has no auctions' do
      expect(rows.first).to have_attributes(auction: nil, auction_state: nil)
    end

    it 'reports the open sales window' do
      auction = create(:auction, league: league, number: 2, status: :sales, deadline: 2.days.from_now)

      expect(rows.first).to have_attributes(auction: auction, auction_state: :sales)
    end

    it 'carries the sales deadline' do
      deadline = 2.days.from_now
      create(:auction, league: league, number: 2, status: :sales, deadline: deadline)

      expect(rows.first.auction_deadline).to be_within(1.second).of(deadline)
    end

    context 'with blind bids running' do
      let(:auction) { create(:auction, league: league, number: 2, status: :blind_bids, deadline: 3.days.ago) }
      let!(:open_round) { create(:auction_round, auction: auction, number: 2, deadline: 1.day.from_now) }

      before { create(:closed_auction_round, auction: auction, number: 1, deadline: 2.days.ago) }

      it 'reports the open round' do
        expect(rows.first).to have_attributes(auction_state: :bids, auction_round: open_round)
      end

      # The auction's own deadline records when the whole thing started; what the manager has to
      # act on is the open round.
      it 'takes the deadline from the round, not the auction' do
        expect(rows.first.auction_deadline).to be_within(1.second).of(open_round.deadline)
      end
    end

    # Between two rounds the cron has closed one and not yet created the next.
    it 'reports blind bids with no round when none is open' do
      auction = create(:auction, league: league, number: 2, status: :blind_bids)
      create(:closed_auction_round, auction: auction, number: 1, deadline: 2.days.ago)

      expect(rows.first).to have_attributes(auction_state: :bids, auction_round: nil, auction_deadline: nil)
    end

    it 'reports a live auction' do
      create(:auction, league: league, number: 2, status: :live)

      expect(rows.first.auction_state).to eq(:live)
    end

    # Leagues::Activator creates every auction of the season up front and fills only base_date; the
    # exact deadline appears when an admin opens it, so a month is all a future auction has.
    it 'falls back to the planned month for an auction nobody has dated' do
      create(:auction, league: league, number: 3, status: :initial, base_date: 'February, 2026')

      expect(rows.first).to have_attributes(auction_state: :upcoming, auction_month: 'February, 2026',
                                            auction_deadline: nil)
    end

    it 'prefers a running auction over a later initial one' do
      running = create(:auction, league: league, number: 2, status: :sales, deadline: 2.days.from_now)
      create(:auction, league: league, number: 3, status: :initial, base_date: 'February, 2026')

      expect(rows.first.auction).to eq(running)
    end

    it 'takes the earliest initial auction when none is running' do
      create(:auction, league: league, number: 4, status: :initial, base_date: 'March, 2026')
      next_up = create(:auction, league: league, number: 3, status: :initial, base_date: 'February, 2026')

      expect(rows.first.auction).to eq(next_up)
    end

    it 'ignores a closed auction' do
      create(:auction, league: league, number: 1, status: :closed)

      expect(rows.first).to have_attributes(auction: nil, auction_state: nil)
    end
  end
end
