require 'rails_helper'
require 'rake'

Rake.application.rake_require('tasks/standings')
Rake::Task.define_task(:environment)

RSpec.describe 'standings rake tasks' do # rubocop:disable RSpec/DescribeClass
  describe 'standings:refresh' do
    let!(:tournament) { create(:tournament, source_id: 55) }

    before { Rake::Task['standings:refresh'].reenable }

    it 'refreshes every tournament that has a source id' do
      allow(Standings::Updater).to receive(:call).and_return(18)

      Rake::Task['standings:refresh'].invoke

      expect(Standings::Updater).to have_received(:call).with(tournament)
    end

    it 'succeeds when a table was written' do
      allow(Standings::Updater).to receive(:call).and_return(18)

      expect { Rake::Task['standings:refresh'].invoke }.not_to raise_error
    end

    # The freeze of 2026-11-08..28 looked exactly like this from the outside: "0 rows" on every
    # tournament, status 0, and league tables that quietly stopped moving for three weeks.
    context 'when nothing was written for any tournament' do
      before { allow(Standings::Updater).to receive(:call).and_return(0) }

      it 'exits non-zero' do
        expect { Rake::Task['standings:refresh'].invoke }.to raise_error(SystemExit)
      end
    end

    # A national tournament has no clubs to place, so Standings::Updater always answers 0 for it.
    # One zero among others is the normal state of the table, not an outage.
    context 'when one tournament wrote nothing and another wrote rows' do
      before do
        other = create(:tournament, source_id: 87)
        allow(Standings::Updater).to receive(:call).with(tournament).and_return(0)
        allow(Standings::Updater).to receive(:call).with(other).and_return(20)
      end

      it 'succeeds' do
        expect { Rake::Task['standings:refresh'].invoke }.not_to raise_error
      end
    end
  end
end
