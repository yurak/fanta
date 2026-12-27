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

    def initialize(question:, system:, prompt:)
      @question = question
      @system = system
      @prompt = prompt
    end

    def call
      started_at = monotonic_time
      @response = request
      build_reply(@response)
    rescue Error => e
      @error = e.message
      raise
    rescue Anthropic::Errors::APIError, JSON::ParserError => e
      @error = "#{e.class}: #{e.message}".gsub(api_key, '[FILTERED]')
      raise Error, @error, cause: nil
    ensure
      log_call(((monotonic_time - started_at) * 1000).round)
    end

    private

    attr_reader :question, :system, :prompt

    # A refused or cut answer is paid for as well, so it is logged whatever the outcome. The log must
    # not cost the manager his answer.
    def log_call(duration_ms)
      question.assistant_calls.create!(
        system: system, prompt: prompt, error: @error, duration_ms: duration_ms, **response_attributes
      )
    rescue StandardError => e
      Rollbar.error(e, assistant_question_id: question.id)
    end

    def response_attributes
      return {} unless @response

      {
        model: @response.model.to_s,
        message_id: @response.id,
        stop_reason: @response.stop_reason.to_s,
        input_tokens: @response.usage.input_tokens,
        output_tokens: @response.usage.output_tokens,
        cost: Pricing.cost(@response.model, @response.usage),
        response: answer_text(@response)
      }
    end

    def monotonic_time
      Process.clock_gettime(Process::CLOCK_MONOTONIC)
    end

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

      text = answer_text(response)
      raise Error, 'Answer has no text' unless text

      Reply.new(payload: JSON.parse(text), model: response.model.to_s,
                input_tokens: response.usage.input_tokens, output_tokens: response.usage.output_tokens)
    end

    def answer_text(response)
      response.content.reverse.find { |block| block.type == :text }&.text
    end

    def api_key
      @api_key ||= Rails.application.credentials.dig(Rails.env.to_sym, :anthropic, :api_key).presence ||
        ENV['ANTHROPIC_API_KEY'].presence ||
        raise(Error, 'Anthropic API key is not configured')
    end
  end
end
