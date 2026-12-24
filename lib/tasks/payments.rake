namespace :payments do
  # Nothing but failures means a revoked token or the bank being down: let the healthcheck go red.
  report = lambda do |task, result|
    puts "#{task} checked=#{result[:checked]} failed=#{result[:failed]}"
    abort "#{task}: every request to monobank failed" if result[:failed].positive? && result[:failed] == result[:checked]
  end

  # rake 'payments:sync'
  desc 'Ask monobank about invoices that are open or await a refund'
  task(sync: :environment) { report.call('payments:sync', JoinPayments::Syncer.call) }

  # rake 'payments:sync_refunds'
  desc 'Ask monobank whether recent payments have been refunded'
  task(sync_refunds: :environment) { report.call('payments:sync_refunds', JoinPayments::Syncer.call(refunds: true)) }
end
