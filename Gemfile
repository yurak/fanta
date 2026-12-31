source 'https://rubygems.org'
git_source(:github) { |repo| "https://github.com/#{repo}.git" }

ruby '3.4.13'

gem 'rails', '~> 8.1.0'
gem 'pg'

# Pinned to 2.x: connection_pool 3.x changed ConnectionPool.new signature, incompatible with react_on_rails 13.4.0
gem 'connection_pool', '~> 2.4'

gem 'audited', '~> 5.8'
gem 'active_model_serializers', '~> 0.10.0'
gem 'base64'
gem 'bootsnap', '>= 1.1.0', require: false
gem 'bootstrap', '4.3.1'
gem 'cancancan'
gem 'chartkick', '3.4.0'
gem 'coveralls_reborn', '~> 0.28.0', require: false
gem 'countries'
gem 'devise', '~> 4.9'
gem 'devise-bootstrap-views', '~> 1.0'
gem 'dotenv-rails', require: 'dotenv/rails-now'
gem 'flag-icons-rails'
gem 'haml', '~> 7.2'
gem 'haml-rails', '~> 2.0'
gem 'jquery-rails', '~> 4.4.0'
gem 'kaminari'
gem 'lograge'
gem 'mcp', '~> 1.15'
# telegram-bot -> httpclient requires `mutex_m`, which Ruby 3.4 moved out of the default gems
gem 'mutex_m'
gem 'puma', '~> 7.2'
gem 'rails_admin', '~> 3.3'
gem 'rollbar'
gem 'rails-i18n', '~> 8.0'
gem 'rb-readline'
gem 'aws-sdk-s3', require: false
gem 'mini_magick'
gem 'rest-client'
gem 'rswag-api'
gem 'rswag-ui'
gem 'rubocop', '~> 1.76', require: false
gem 'rubocop-factory_bot', require: false
gem 'rubocop-rails', require: false
gem 'rubocop-rspec', require: false
gem 'sassc-rails'
gem 'sprockets', '3.7.2'
gem 'telegram-bot'
gem 'time_difference'
gem 'whenever', require: false
gem 'shakapacker', "= 7.1"
gem 'react_on_rails', "= 13.4"
gem 'i18n-js'
gem 'playwright-ruby-client'

group :development, :test do
  gem 'brakeman', require: false
  gem 'bundler-audit', require: false
  gem 'factory_bot_rails', '6.2.0'
  # factory_bot 6.2 requires `observer`, which Ruby 3.4 moved out of the default gems
  gem 'observer'
  gem 'rspec-rails'
  gem 'rswag-specs'
  gem 'vcr'
  gem 'webmock'
  gem 'dotenv'
  gem 'listen'
end

group :development do
  gem 'bullet'
  gem 'capistrano', '3.17', require: false
  gem 'capistrano-rails', '~> 1.4', require: false
  gem 'capistrano-passenger', '~> 0.2.0'
  gem 'capistrano-rvm'
  gem 'capistrano-yarn'
  gem 'benchmark', require: 'benchmark'
  gem 'query_diet'
  gem 'web-console', '>= 3.3.0'
end

group :test do
  gem 'database_cleaner'
  gem 'ffaker'
  gem 'rails-controller-testing'
  gem 'rake'
  gem 'selenium-webdriver'
  gem 'shoulda-matchers', require: false
  gem 'simplecov', require: false
  gem 'timecop'
  gem 'webdrivers'
end
