# config valid for current version and patch releases of Capistrano
lock "~> 3.17"

set :application, "fanta"
set :repo_url, "https://github.com/yurak/fanta"
set :branch, ENV['BRANCH'] || 'master'

append :linked_files, 'config/master.key', 'config/application.yml'

# Default branch is :master
# ask :branch, `git rev-parse --abbrev-ref HEAD`.chomp

# Default deploy_to directory is /var/www/my_app_name
# set :deploy_to, "/var/www/my_app_name"

# Default value for :format is :airbrussh.
# set :format, :airbrussh

# You can configure the Airbrussh format using :format_options.
# These are the defaults.
# set :format_options, command_output: true, log_file: "log/capistrano.log", color: :auto, truncate: :auto

# Default value for :pty is false
# set :pty, true

# Default value for :linked_files is []
# append :linked_files, "config/database.yml"

# Default value for linked_dirs is []
# append :linked_dirs, "log", "tmp/pids", "tmp/cache", "tmp/sockets", "public/system"

# Default value for default_env is {}
# set :default_env, { path: "/opt/ruby/bin:$PATH" }

# Default value for local_user is ENV['USER']
# set :local_user, -> { `git config user.name`.chomp }

# Default value for keep_releases is 5
# set :keep_releases, 5

# Uncomment the following to require manually verifying the host key before first deploy.
# set :ssh_options, verify_host_key: :secure
set :linked_dirs, fetch(:linked_dirs, []).push('log', 'tmp/pids', 'tmp/cache', 'tmp/sockets', 'vendor/bundle', 'public/system', 'public/uploads', 'node_modules')
set :rvm_ruby_version, 'ruby-3.4.13'
set :passenger_restart_with_touch, true

set :whenever_roles, -> { ENV['SKIP_CRON'] ? [] : :db }

namespace :imagemagick do
  desc 'Ensure ImageMagick (convert) is installed on the server (required for logo uploads)'
  task :check do
    on roles(:app) do
      unless test('command -v convert')
        raise 'ImageMagick is not installed on the server (convert not found). ' \
              'Install it before deploying: sudo apt-get update && sudo apt-get install -y imagemagick'
      end
    end
  end
end

before 'deploy:starting', 'imagemagick:check'
