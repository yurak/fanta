require 'rails_helper'
require 'rake'

Rake.application.rake_require('tasks/payments')
Rake::Task.define_task(:environment)

RSpec.describe 'payments rake tasks' do # rubocop:disable RSpec/DescribeClass
  subject(:sync) { Rake::Task['payments:sync'].tap(&:reenable).invoke }

  it 'goes red when the bank answers nothing' do
    allow(JoinPayments::Syncer).to receive(:call).and_return(checked: 2, failed: 2)

    expect { sync }.to raise_error(SystemExit)
  end

  it 'stays green when there is nothing to check' do
    allow(JoinPayments::Syncer).to receive(:call).and_return(checked: 0, failed: 0)

    expect { sync }.not_to raise_error
  end
end
