namespace :standings do
  # rake standings:refresh
  desc 'Refresh league tables from FotMob for every tournament that has a source id'
  task refresh: :environment do
    tournaments = Tournament.where.not(source_id: nil).order(:id)
    rows = tournaments.map { |tournament| [tournament.name, Standings::Updater.call(tournament)] }
    rows.each { |name, count| puts "#{name}: #{count} rows" }
    total = rows.sum(&:last)
    puts "Done. Tournaments: #{rows.size}, rows: #{total}"

    abort("standings:refresh wrote 0 rows across all #{rows.size} tournaments") if rows.any? && total.zero?
  end

  # rake standings:backfill_club_ids
  desc 'Fill clubs.fotmob_id from the FotMob ids of matches we already imported'
  task backfill_club_ids: :environment do
    Tournament.where.not(source_id: nil).order(:id).each do |tournament|
      puts "#{tournament.name}: #{Clubs::FotmobIdBackfiller.call(tournament)} clubs"
    end
  end
end
