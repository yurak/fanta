# rubocop:disable RSpec/DescribeClass
require 'rails_helper'
require 'rake'

Rake.application.rake_require('tasks/mcp')
Rake::Task.define_task(:environment)

RSpec.describe 'mcp rake tasks' do
  describe 'mcp:token' do
    before { Rake::Task['mcp:token'].reenable }

    it 'prints a token that belongs to the user' do
      user = create(:user, :with_mcp)
      output = StringIO.new
      allow($stdout).to receive(:write) { |*parts| output.write(*parts) }

      Rake::Task['mcp:token'].invoke(user.email)

      expect(User.for_mcp_token(output.string[/\h{64}/])).to eq(user)
    end

    it 'aborts when access is switched off', :aggregate_failures do
      user = create(:user)

      expect { Rake::Task['mcp:token'].invoke(user.email) }
        .to raise_error(SystemExit).and output(/not enabled/).to_stderr
      expect(user.reload.mcp_token_digest).to be_nil
    end

    it 'aborts on an unknown email' do
      expect { Rake::Task['mcp:token'].invoke('nobody@example.com') }
        .to raise_error(SystemExit).and output(/not found/).to_stderr
    end
  end
end
# rubocop:enable RSpec/DescribeClass
