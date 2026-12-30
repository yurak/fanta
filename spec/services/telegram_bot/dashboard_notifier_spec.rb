# frozen_string_literal: true

require 'rails_helper'

RSpec.describe TelegramBot::DashboardNotifier do
  subject(:notifier) { described_class.new(user) }

  let(:user) { create(:user, :with_profile, time_zone: 'Kyiv', locale: 'ua') }
  # FFaker company names carry an apostrophe often enough to flake a comparison against the escaped
  # string, so every name this spec asserts on is pinned.
  let(:league) { create(:active_league, name: 'Serie A Uno') }
  let!(:team) { create(:team, user: user, league: league, human_name: 'Dynamo') }

  let(:routes) { Rails.application.routes.url_helpers }

  before { league.tournament.update(icon: '🇮🇹') }

  def round(deadline)
    create(:tournament_round, tournament: league.tournament, deadline: deadline)
  end

  def open_tour(deadline = 3.hours.from_now)
    create(:set_lineup_tour, league: league, number: 13, tournament_round: round(deadline))
  end

  describe '#text' do
    it 'is nil when the manager has no active league' do
      team.update(league: create(:archived_league))

      expect(notifier.text).to be_nil
    end

    it 'opens with the header in the manager time zone' do
      expect(notifier.text).to start_with('📊 Твої ліги (Kyiv):')
    end

    it 'ends with the hashtag' do
      expect(notifier.text).to end_with('#dashboard')
    end

    it 'names the league and the team' do
      expect(notifier.text).to include('🇮🇹 <b>Serie A Uno</b> — Dynamo')
    end

    it 'still lists a league that has no tour' do
      expect(notifier.text).to include('Serie A Uno</b> — Dynamo')
    end

    it 'leaves out the tour line when there is no tour' do
      expect(notifier.text).not_to include('⚽️')
    end

    # Telegram rejects the whole message with a 400 on an unescaped & in HTML parse mode, and the
    # manager then simply never gets it.
    it 'escapes an ampersand in the league name' do
      league.update(name: 'Bravery&Stupidity')

      expect(notifier.text).to include('Bravery&amp;Stupidity')
    end

    it 'renders in English for an English manager' do
      user.update(locale: 'en')

      expect(notifier.text).to start_with('📊 Your leagues (Kyiv):')
    end

    context 'with an open tour and no lineup' do
      before { open_tour }

      it 'marks the lineup as missing' do
        expect(notifier.text).to include('склад ❌')
      end

      it 'shows the tour number and the deadline in the manager time zone' do
        deadline = user.local_time(Tour.last.tournament_round.deadline, '%d.%m %H:%M')

        expect(notifier.text).to include("Тур 13</a> · дедлайн #{deadline}")
      end

      it 'links the tour to its page' do
        expect(notifier.text).to include("<a href=\"#{routes.tour_url(Tour.last)}\">")
      end
    end

    it 'marks the lineup as set once one exists' do
      create(:lineup, tour: open_tour, team: team)

      expect(notifier.text).to include('склад ✅')
    end

    it 'says the matches are in play for a locked tour' do
      create(:locked_tour, league: league, number: 13, tournament_round: round(1.hour.ago))

      expect(notifier.text).to include('матчі йдуть')
    end

    # A postponed round reaches the card only when the league has nothing else, and until this
    # branch existed it fell through to nil there and the league was listed with no round line.
    it 'says the matches are in play for a postponed tour too' do
      create(:postponed_tour, league: league, number: 13, tournament_round: round(1.hour.ago))

      expect(notifier.text).to include('матчі йдуть')
    end

    it 'lists both rounds when one is being played and the next is open' do
      create(:locked_tour, league: league, number: 13, tournament_round: round(1.hour.ago))
      create(:set_lineup_tour, league: league, number: 14, tournament_round: round(3.hours.from_now))

      expect(notifier.text).to include('Тур 14').and include('Тур 13')
    end

    it 'says an unopened tour is not open yet' do
      create(:tour, league: league, number: 14, tournament_round: round(5.days.from_now))

      expect(notifier.text).to include('ще не відкрито')
    end

    it 'says every tour is played once the league is done' do
      create(:closed_tour, league: league, number: 38, tournament_round: round(5.days.ago))

      expect(notifier.text).to include('Усі тури зіграно')
    end

    describe 'the auction line' do
      it 'shows the sales window with its deadline' do
        auction = create(:auction, league: league, number: 2, status: :sales, deadline: 2.days.from_now)

        expect(notifier.text).to include('Продажі перед аукціоном 2')
          .and include("<a href=\"#{routes.sales_league_auction_url(league, auction)}\">")
      end

      it 'shows the open bidding round with its deadline' do
        auction = create(:auction, league: league, number: 2, status: :blind_bids)
        open_round = create(:auction_round, auction: auction, number: 2, deadline: 1.day.from_now)
        deadline = user.local_time(open_round.deadline, '%d.%m %H:%M')

        expect(notifier.text).to include("Етап 2 аукціону 2</a> · дедлайн #{deadline}")
          .and include("<a href=\"#{routes.auction_round_url(open_round)}\">")
      end

      it 'says the next bidding round is coming when none is open' do
        create(:auction, league: league, number: 2, status: :blind_bids)

        expect(notifier.text).to include('наступний етап відкриється скоро')
      end

      it 'shows a live auction' do
        create(:auction, league: league, number: 2, status: :live)

        expect(notifier.text).to include('живі торги')
      end

      it 'shows the planned month for an auction nobody has dated' do
        create(:auction, league: league, number: 3, status: :initial, base_date: 'February, 2026')

        expect(notifier.text).to include('Аукціон 3</a> · February, 2026')
      end

      # Without a calendar entry there is no date and no month — inventing one would be worse than
      # leaving the line out.
      it 'leaves the line out for an undated auction with no month' do
        create(:auction, league: league, number: 3, status: :initial, base_date: nil)

        expect(notifier.text).not_to include('🛒')
      end
    end

    describe 'with several leagues' do
      let(:other_league) { create(:active_league, name: 'La Liga Dos') }

      before do
        create(:team, user: user, league: other_league, human_name: 'Rayo')
        open_tour
        create(:set_lineup_tour, league: other_league, number: 9,
                                 tournament_round: create(:tournament_round, tournament: other_league.tournament,
                                                                             deadline: 5.days.from_now))
      end

      it 'lists both leagues' do
        expect(notifier.text).to include('Serie A Uno').and include('La Liga Dos')
      end

      it 'puts the nearest deadline first' do
        expect(notifier.text.index('Serie A Uno')).to be < notifier.text.index('La Liga Dos')
      end

      it 'separates the blocks with a blank line' do
        expect(notifier.text).to include("\n\n🇮🇹 <b>La Liga Dos</b>").or include("\n\n🇮🇹 <b>Serie A Uno</b>")
      end
    end
  end

  describe '#call' do
    before { allow(TelegramBot::Sender).to receive(:call).and_return(true) }

    it 'sends the message as HTML' do
      notifier.call

      expect(TelegramBot::Sender).to have_received(:call).with(
        user, a_string_including('Serie A Uno'), parse_mode: 'HTML', disable_web_page_preview: true
      )
    end

    it { expect(notifier.call).to be(true) }

    context 'when there is nothing to show' do
      before { team.update(league: create(:archived_league)) }

      it { expect(notifier.call).to be(false) }

      it 'does not call Sender' do
        notifier.call

        expect(TelegramBot::Sender).not_to have_received(:call)
      end
    end
  end
end
