module LineupAssistant
  class Client < ApplicationService
    class Error < StandardError; end

    Reply = Data.define(:payload, :model, :input_tokens, :output_tokens)

    MODEL = :'claude-opus-5-6'
    MAX_TOKENS = 16_000
    TIMEOUT = 90
    FALLBACK_BETA = 'server-side-fallback-2026-07-01'.freeze

    SCHEMA = {
      type: 'object',
      properties: {
        reply: { type: 'string' },
        formation: { type: 'string' },
        lineup: {
          type: 'array',
          items: {
            type: 'object',
            properties: { slot: { type: 'integer' }, player_id: { type: 'integer' } },
            required: %w[slot player_id],
            additionalProperties: false
          }
        },
        risks: { type: 'array', items: { type: 'string' } }
      },
      required: %w[reply formation lineup risks],
      additionalProperties: false
    }.freeze

    def initialize(system:, prompt:)
      @system = system
      @prompt = prompt
    end

    def call
      build_reply(request)
    rescue Anthropic::Errors::APIError, JSON::ParserError => e
      raise Error, "#{e.class}: #{e.message}".gsub(api_key, '[FILTERED]'), cause: nil
    end

    private

    attr_reader :system, :prompt

    def request
      Anthropic::Client.new(api_key: api_key, timeout: TIMEOUT, max_retries: 0).beta.messages.create(
        model: MODEL,
        max_tokens: MAX_TOKENS,
        system_: system,
        messages: [{ role: 'user', content: prompt }],
        output_config: { effort: :medium, format_: { type: :json_schema, schema: SCHEMA } },
        betas: [FALLBACK_BETA],
        fallbacks: :default
      )
    end

    def build_reply(response)
      raise Error, "Answer stopped with #{response.stop_reason}" unless response.stop_reason == :end_turn

      text = response.content.reverse.find { |block| block.type == :text }
      raise Error, 'Answer has no text' unless text

      Reply.new(payload: JSON.parse(text.text), model: response.model.to_s,
                input_tokens: response.usage.input_tokens, output_tokens: response.usage.output_tokens)
    end

    def api_key
      @api_key ||= Rails.application.credentials.dig(Rails.env.to_sym, :anthropic, :api_key).presence ||
        ENV['ANTHROPIC_API_KEY'].presence ||
        raise(Error, 'Anthropic API key is not configured')
    end
  end
end
