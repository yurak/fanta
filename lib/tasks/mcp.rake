namespace :mcp do
  desc 'Issue a personal MCP token by email (replaces the previous one, shown once)'
  task :token, [:email] => :environment do |_t, args|
    user = User.find_by(email: args[:email])
    abort "User #{args[:email].inspect} not found" unless user
    abort "MCP is not enabled for #{user.email}" unless user.mcp_enabled?

    puts user.regenerate_mcp_token!
  end
end
