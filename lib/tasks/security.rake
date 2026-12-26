namespace :security do
  desc 'Run brakeman and bundler-audit, the same way CI does'
  task :check do
    ok = system('bundle exec brakeman --quiet --no-pager --exit-on-warn')
    ok &= system('bundle exec bundle-audit check --update')
    abort('security:check failed') unless ok
  end
end

desc 'Alias for security:check'
task security: 'security:check'
