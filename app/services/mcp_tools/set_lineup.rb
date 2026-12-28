module McpTools
  class SetLineup < MCP::Tool
    SAVED = 'Saved.'.freeze
    TURNED_OFF = 'Changing lineups is turned off. The manager can allow it in the profile, section "Claude".'.freeze
    CODE = { type: 'string', description: 'The code check_lineup returned for exactly these arguments.' }.freeze

    tool_name 'set_lineup'
    title 'Set a lineup'
    description 'Saves a lineup, replacing the one already set for that tour. Call it only after the user has seen ' \
                'the check_lineup result and agreed to it. Pass the same arguments as to check_lineup plus its code.'
    input_schema(properties: DraftSchema::PROPERTIES.merge(code: CODE), required: [*DraftSchema::REQUIRED, 'code'])
    annotations(read_only_hint: false, destructive_hint: true, idempotent_hint: false, open_world_hint: false)

    def self.call(server_context:, code:, **arguments)
      user = server_context[:user]
      return Reply.call(TURNED_OFF, error: true) unless user.mcp_write_enabled?

      new(user, DraftSchema.attributes(arguments)).save(code)
    end

    def initialize(user, attributes)
      @user = user
      @attributes = attributes
    end

    def save(code)
      result = Lineups::Saver.call(user, attributes, code)
      return Reply.call(result.errors.join("\n"), error: true) if result.errors.any?

      log(result.lineup)
      Reply.call(saved_text)
    end

    private

    attr_reader :user, :attributes

    def log(lineup)
      Rails.logger.info("[mcp] lineup saved user=#{user.id} team=#{lineup.team_id} tour=#{lineup.tour_id} lineup=#{lineup.id}")
    end

    def saved_text
      [SAVED, *DraftText.new(Lineups::Draft.new(user, **attributes), user).lines].join("\n")
    end
  end
end
