module McpTools
  class CheckLineup < MCP::Tool
    NOT_SAVED = 'Nothing is saved yet. Show this lineup to the user and save it only after they agree.'.freeze

    tool_name 'check_lineup'
    title 'Check a lineup'
    description 'Checks a lineup without saving it, prints it and returns a code for this exact lineup. Call ' \
                'my_lineups first for team_id and tour_id, then lineup_options for the modules and player ids, ' \
                'then this. Pass player ids only, never names.'
    input_schema(properties: DraftSchema::PROPERTIES, required: DraftSchema::REQUIRED)
    annotations(read_only_hint: true, destructive_hint: false, idempotent_hint: true, open_world_hint: false)

    def self.call(server_context:, **arguments)
      user = server_context[:user]
      draft = Lineups::Draft.new(user, **DraftSchema.attributes(arguments))
      failed = draft.errors.any?
      text = failed ? draft.errors.join("\n") : new(draft, user).text

      MCP::Tool::Response.new([{ type: 'text', text: text }], error: failed)
    end

    def initialize(draft, user)
      @draft = draft
      @user = user
    end

    def text
      [*DraftText.new(draft, user).lines, *warning_lines, DraftText::INJURIES, NOT_SAVED, "code: #{draft.code}"].join("\n")
    end

    private

    attr_reader :draft, :user

    def warning_lines
      return [] if draft.warnings.empty?

      ['Warnings:', *draft.warnings.map { |warning| "- #{warning}" }]
    end
  end
end
