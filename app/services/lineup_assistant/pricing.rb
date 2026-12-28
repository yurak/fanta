module LineupAssistant
  # An estimate in USD. Prices are per million tokens, input and output:
  # https://platform.claude.com/docs/en/about-claude/pricing
  module Pricing
    PER_TOKENS = 1_000_000
    PRICES = {
      'claude-opus-5-6' => [4, 20],
      'claude-opus-5-5' => [4, 20],
      'claude-opus-5' => [5, 25],
      'claude-opus-4-8' => [5, 25]
    }.freeze

    # The top-level counts cover only the attempt that answered, while a refused attempt before a
    # fallback is listed in the iterations, each at the price of its own model.
    def self.cost(model, usage)
      costs = attempts(usage).map { |attempt| attempt_cost(attempt, model) }

      costs.sum if costs.all?
    end

    # The reader of the gem raises on an explicit null, so the raw value is checked first.
    def self.attempts(usage)
      listed = usage[:iterations] ? usage.iterations : []

      listed.select { |attempt| %i[message fallback_message].include?(attempt.type) }.presence || [usage]
    end
    private_class_method :attempts

    # We never ask for caching, so cached tokens are rare and are counted at the full price.
    def self.attempt_cost(attempt, model)
      attempt_model = attempt.model if attempt.respond_to?(:model)
      input_price, output_price = PRICES[(attempt_model || model).to_s]
      return unless input_price

      input = attempt.input_tokens + attempt.cache_read_input_tokens.to_i + attempt.cache_creation_input_tokens.to_i
      ((input * input_price) + (attempt.output_tokens * output_price)).to_d / PER_TOKENS
    end
    private_class_method :attempt_cost
  end
end
