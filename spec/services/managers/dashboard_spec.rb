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

  def entry(row = rows.first)
    row.tours.first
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

      # Nothing can be done about either, but a round being played has live scores and your lineup
      # in them; a round that has not opened has nothing to look at yet.
      context 'with another league whose tour has not opened' do
        let(:not_open) { create(:active_league) }

        before do
          create(:team, user: user, league: not_open)
          create(:tour, league: not_open,
                        tournament_round: create(:tournament_round, tournament: not_open.tournament,
                                                                    deadline: 6.days.from_now))
        end

        it 'puts the tour in play above the one that has not opened' do
          expect(rows.map(&:league)).to eq([league, later_league, in_play, not_open, undated_league])
        end
      end
    end

    # A round is given its deadline when the admin opens it, so an inactive tour often has none at
    # all. Undated is not "due first": it sorts behind every inactive tour whose date is known.
    context 'with two leagues whose tours have not opened' do
      let(:dated) { create(:active_league) }
      let(:undated) { create(:active_league) }

      before do
        create(:team, user: user, league: dated)
        create(:team, user: user, league: undated)

        create(:tour, league: dated,
                      tournament_round: create(:tournament_round, tournament: dated.tournament,
                                                                  deadline: 9.days.from_now))
        create(:tour, league: undated,
                      tournament_round: create(:tournament_round, tournament: undated.tournament,
                                                                  deadline: nil))
      end

      it 'puts the tour with no deadline after the one that has one' do
        expect(rows.map(&:league)).to eq([league, later_league, dated, undated, undated_league])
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
      expect(rows.first.tours).to be_empty
    end

    it 'is :open while the lineup can be set' do
      tour = create(:set_lineup_tour, league: league, tournament_round: round(3.hours.from_now))

      expect(entry).to have_attributes(tour: tour, state: :open)
    end

    it 'carries the deadline from the tournament round' do
      deadline = 3.hours.from_now
      create(:set_lineup_tour, league: league, tournament_round: round(deadline))

      expect(entry.deadline).to be_within(1.second).of(deadline)
    end

    it 'is :in_play for a locked tour' do
      create(:locked_tour, league: league, tournament_round: round(1.hour.ago))

      expect(entry.state).to eq(:in_play)
    end

    # A rescheduled tour stays postponed and is never re-locked, so it is a state of its own: its
    # matches are still played and scored, but some of them are ahead rather than under way.
    it 'is :postponed for a postponed tour' do
      create(:postponed_tour, league: league, tournament_round: round(1.hour.ago))

      expect(entry.state).to eq(:postponed)
    end

    def join_a_league_whose_tour_has_not_opened
      other = create(:active_league)
      create(:team, user: user, league: other)
      create(:tour, league: other,
                    tournament_round: create(:tournament_round, tournament: other.tournament,
                                                                deadline: 5.days.from_now))
    end

    # Same tier as a locked round, so splitting the two changed the wording and nothing else.
    it 'ranks a postponed tour level with one in play' do
      create(:postponed_tour, league: league, tournament_round: round(1.hour.ago))
      join_a_league_whose_tour_has_not_opened

      expect(rows.map { |row| entry(row)&.state }).to eq(%i[postponed upcoming])
    end

    it 'is :upcoming for a tour that is not open yet' do
      create(:tour, league: league, tournament_round: round(5.days.from_now))

      expect(entry.state).to eq(:upcoming)
    end

    it 'is :finished when every tour is closed' do
      create(:closed_tour, league: league, tournament_round: round(5.days.ago))

      expect(entry.state).to eq(:finished)
    end

    it 'prefers the open tour over one already locked' do
      create(:locked_tour, league: league, tournament_round: round(1.hour.ago))
      open_tour = create(:set_lineup_tour, league: league, tournament_round: round(3.hours.from_now))

      expect(entry.tour).to eq(open_tour)
    end
  end

  # A locked round still being scored and the next one already open are both live for the manager,
  # and a Champions League league regularly runs two group rounds at once, so the card carries two.
  describe 'the rounds on the card' do
    it 'keeps the open round ahead of the one being played' do
      create(:locked_tour, league: league, tournament_round: round(1.hour.ago))
      create(:set_lineup_tour, league: league, tournament_round: round(3.hours.from_now))

      expect(rows.first.tours.map(&:state)).to eq(%i[open in_play])
    end

    it 'leaves a postponed round out when something else is running' do
      create(:postponed_tour, league: league, tournament_round: round(1.hour.ago))
      create(:set_lineup_tour, league: league, tournament_round: round(3.hours.from_now))

      expect(rows.first.tours.map(&:state)).to eq(%i[open])
    end

    it 'orders two open rounds by deadline' do
      later = create(:set_lineup_tour, league: league, tournament_round: round(2.days.from_now))
      sooner = create(:set_lineup_tour, league: league, tournament_round: round(3.hours.from_now))

      expect(rows.first.tours.map(&:tour)).to eq([sooner, later])
    end

    it 'stops at two' do
      3.times { |i| create(:set_lineup_tour, league: league, tournament_round: round((i + 1).hours.from_now)) }

      expect(rows.first.tours.size).to eq(2)
    end

    it 'falls back to the single unopened round when nothing is running' do
      tour = create(:tour, league: league, tournament_round: round(5.days.from_now))

      expect(rows.first.tours.map(&:tour)).to eq([tour])
    end

    # Both rounds are read from the same preloaded fixtures, so a swap here would show the manager
    # one round's opponent under the other round's number.
    it 'gives each round its own fixture' do
      locked = create(:locked_tour, league: league, tournament_round: round(1.hour.ago))
      open_tour = create(:set_lineup_tour, league: league, tournament_round: round(3.hours.from_now))
      [locked, open_tour].each { |tour| create(:match, tour: tour, host: team, guest: create(:team, league: league)) }

      expect(rows.first.tours.map { |tour| tour.match.tour }).to eq([open_tour, locked])
    end
  end

  describe 'how many of the eleven have played' do
    let!(:tour) { create(:locked_tour, league: league, tournament_round: round(2.hours.ago)) }
    let(:opponent) { create(:team, league: league) }

    def lineup_for(side, scored)
      create(:lineup, tour: tour, team: side).tap do |lineup|
        scored.times { create(:match_player, :with_score, lineup: lineup, real_position: 'W/A') }
      end
    end

    before { create(:match, tour: tour, host: team, guest: opponent) }

    it 'counts the scored players of his own lineup' do
      lineup_for(team, 7)

      expect(entry.my_played).to eq(7)
    end

    it 'counts them for the opponent as well' do
      lineup_for(team, 7)
      lineup_for(opponent, 3)

      expect(entry.opponent_played).to eq(3)
    end

    # A locked round where nobody has kicked off yet is nought of eleven, not "unknown": the zero
    # is what tells the manager the scores are still to come.
    it 'is zero for a lineup nobody has scored yet' do
      lineup_for(team, 0)

      expect(entry.my_played).to eq(0)
    end

    it 'is nil where there is no lineup' do
      lineup_for(team, 2)

      expect(entry.opponent_played).to be_nil
    end

    # A bench player who scored is not one of the eleven, and counting him would put 12 on a card
    # that reads "of 11".
    it 'leaves out a substitute' do
      lineup = lineup_for(team, 2)
      create(:match_player, :with_score, lineup: lineup, real_position: nil)

      expect(entry.my_played).to eq(2)
    end
  end

  describe 'lineup_set' do
    let!(:tour) { create(:set_lineup_tour, league: league, tournament_round: round(3.hours.from_now)) }

    it 'is false with no lineup' do
      expect(entry.lineup_set).to be(false)
    end

    it 'is true once a lineup exists' do
      create(:lineup, tour: tour, team: team)

      expect(entry.lineup_set).to be(true)
    end

    # The dashboard answers "is there a lineup", not "did you build it yourself".
    it 'is true for an auto-cloned lineup' do
      create(:lineup, tour: tour, team: team, creation_type: :auto_cloned)

      expect(entry.lineup_set).to be(true)
    end

    it 'ignores a lineup another team set for the same tour' do
      create(:lineup, tour: tour, team: create(:team, league: league))

      expect(entry.lineup_set).to be(false)
    end
  end

  describe 'the fixture' do
    let!(:tour) { create(:locked_tour, league: league, tournament_round: round(2.hours.ago)) }
    let(:opponent) { create(:team, league: league) }

    def play(host, guest)
      create(:match, tour: tour, host: host, guest: guest)
      create(:lineup, tour: tour, team: host, final_score: 85.4, final_goals: 2)
      create(:lineup, tour: tour, team: guest, final_score: 79.1, final_goals: 1)
    end

    context 'when the manager is the host' do
      before { play(team, opponent) }

      it 'names the opponent' do
        expect(entry.opponent).to eq(opponent)
      end

      it 'carries his own lineup' do
        expect(entry.my_lineup.final_score.to_f).to eq(85.4)
      end

      it 'carries the opponent lineup' do
        expect(entry.opponent_lineup.final_score.to_f).to eq(79.1)
      end
    end

    # The fixture is stored one way round and read from either end, so the side the manager is on
    # decides which lineup is "his" — getting this backwards would show every away manager his
    # opponent's score as his own.
    context 'when the manager is the guest' do
      before { play(opponent, team) }

      it 'names the opponent' do
        expect(entry.opponent).to eq(opponent)
      end

      it 'carries his own lineup' do
        expect(entry.my_lineup.final_score.to_f).to eq(79.1)
      end

      it 'carries the opponent lineup' do
        expect(entry.opponent_lineup.final_score.to_f).to eq(85.4)
      end
    end

    context 'without a fixture' do
      before { create(:lineup, tour: tour, team: team, final_score: 84.0) }

      it 'has no opponent' do
        expect(entry.opponent).to be_nil
      end

      # A fanta league plays no fixtures, so the manager's own score is all there is — and it must
      # still arrive, or the card has nothing to show.
      it 'still carries his own lineup' do
        expect(entry.my_lineup.final_score.to_f).to eq(84.0)
      end
    end
  end

  # Fixtures and lineups are fetched for every league at once. Asked per row they would be four
  # more queries per league on a page whose whole point is the manager who plays in twenty.
  describe 'the cost of the fixtures' do
    def manager_playing_in(league_count)
      create(:user).tap do |manager|
        league_count.times { play_a_round_for(manager) }
      end
    end

    def play_a_round_for(manager)
      other = create(:active_league)
      mine = create(:team, user: manager, league: other)
      tour = create(:locked_tour, league: other,
                                  tournament_round: create(:tournament_round, tournament: other.tournament,
                                                                              deadline: 2.hours.ago))
      rival = create(:team, league: other)
      create(:match, tour: tour, host: mine, guest: rival)
      create(:lineup, tour: tour, team: mine)
      create(:lineup, tour: tour, team: rival)
    end

    def queries_for(league_count)
      manager = manager_playing_in(league_count)

      n = 0
      sub = ActiveSupport::Notifications.subscribe('sql.active_record') do |_name, _s, _f, _id, payload|
        n += 1 unless payload[:name].to_s =~ /SCHEMA|TRANSACTION/
      end
      described_class.call(manager).each do |row|
        row.tours.each { |tour| [tour.opponent, tour.my_lineup, tour.opponent_lineup] }
      end
      ActiveSupport::Notifications.unsubscribe(sub)
      n
    end

    it 'costs the same for five leagues as for two' do
      expect(queries_for(5)).to eq(queries_for(2))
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
