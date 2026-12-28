RSpec.describe LineupAssistant::Pricing do
  def usage(input, output, iterations: nil, **cache)
    Anthropic::Beta::BetaUsage.new(input_tokens: input, output_tokens: output, iterations: iterations, **cache)
  end

  def attempt(type, model, input, output)
    { type: type, model: model, input_tokens: input, output_tokens: output,
      cache_read_input_tokens: 0, cache_creation_input_tokens: 0 }
  end

  it 'prices input and output separately' do
    expect(described_class.cost('claude-opus-5-6', usage(16_171, 1_970))).to eq(BigDecimal('0.104084'))
  end

  it 'adds cached tokens' do
    expect(described_class.cost('claude-opus-5-6', usage(0, 0, cache_read_input_tokens: 1_000_000))).to eq(4)
  end

  it 'prices each attempt of a fallback at its own model' do
    iterations = [attempt(:message, 'claude-opus-5-6', 1_000_000, 0),
                  attempt(:fallback_message, 'claude-opus-4-8', 1_000_000, 1_000_000)]

    expect(described_class.cost('claude-opus-4-8', usage(1_000_000, 1_000_000, iterations: iterations))).to eq(34)
  end

  it 'has no cost for a model without a price' do
    expect(described_class.cost('claude-unknown', usage(100, 10))).to be_nil
  end
end
