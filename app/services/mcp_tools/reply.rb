module McpTools
  module Reply
    def self.call(text, error: false)
      MCP::Tool::Response.new([{ type: 'text', text: text }], error: error)
    end
  end
end
