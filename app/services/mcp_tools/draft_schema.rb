module McpTools
  module DraftSchema
    PROPERTIES = {
      team_id: { type: 'integer', description: 'team_id from my_lineups.' },
      tour_id: { type: 'integer', description: 'tour_id from my_lineups.' },
      module: { type: 'string', description: 'Module name from lineup_options, for example 4-3-3.' },
      main: {
        type: 'array', items: { type: 'integer' },
        minItems: Lineups::Draft::MAIN_SIZE, maxItems: Lineups::Draft::MAIN_SIZE,
        description: 'Player ids from lineup_options, never names, in the slot order of the module.'
      },
      bench: {
        type: 'array', items: { type: 'integer' },
        description: 'Player ids from lineup_options, never names, in substitution order, a goalkeeper first.'
      }
    }.freeze
    REQUIRED = %w[team_id tour_id module main bench].freeze

    def self.attributes(arguments)
      arguments.slice(:team_id, :tour_id, :main, :bench).merge(module_name: arguments[:module])
    end
  end
end
