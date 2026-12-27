require 'webmock/rspec'

RSpec.describe LineupAssistant::Client do
  subject(:reply) { described_class.call(question: question, system: 'Advise', prompt: 'Who plays?') }

  let(:question) { create(:assistant_question) }
  let(:key) { 'sk-ant-test-secret' }
  let(:payload) { { 'reply' => 'Doe', 'formation' => '', 'lineup' => [], 'risks' => [] } }
  let(:content) do
    [{ type: 'text', text: 'ignored' }, { type: 'text', text: payload.to_json }]
  end
  let(:stop_reason) { 'end_turn' }
  let(:body) do
    { id: 'msg_1', type: 'message', role: 'assistant', model: 'claude-opus-5-6', content: content,
      stop_reason: stop_reason, usage: { input_tokens: 120, output_tokens: 30, iterations: nil } }
  end
  let(:credentials_key) { key }

  before do
    allow(Rails.application.credentials).to receive(:dig).and_call_original
    allow(Rails.application.credentials).to receive(:dig).with(:test, :anthropic, :api_key).and_return(credentials_key)
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with('ANTHROPIC_API_KEY').and_return(nil)
    stub_request(:post, endpoint).to_return(status: 200, body: body.to_json,
                                            headers: { 'Content-Type' => 'application/json' })
  end

  def endpoint
    %r{/v1/messages}
  end

  def sent
    request = nil
    expect(a_request(:post, endpoint).with { |r| request = r }).to have_been_made
    request
  end

  it 'returns the parsed last text block with the usage' do
    expect(reply).to have_attributes(payload: payload, model: 'claude-opus-5-6', input_tokens: 120, output_tokens: 30)
  end

  it 'logs the call with its cost' do
    reply

    expect(question.assistant_calls.sole).to have_attributes(
      system: 'Advise', prompt: 'Who plays?', response: payload.to_json, message_id: 'msg_1', error: nil,
      stop_reason: 'end_turn', input_tokens: 120, output_tokens: 30, cost: BigDecimal('0.00108')
    )
  end

  it 'answers even when the call cannot be logged', :aggregate_failures do
    allow(Rollbar).to receive(:error)
    allow(question.assistant_calls).to receive(:create!).and_raise(ActiveRecord::ConnectionNotEstablished)

    expect(reply.payload).to eq(payload)
    expect(Rollbar).to have_received(:error)
  end

  it 'sends the prompt to the model with a refusal fallback', :aggregate_failures do
    reply

    expect(JSON.parse(sent.body)).to include('model' => 'claude-opus-5-6', 'max_tokens' => 16_000, 'system' => 'Advise',
                                             'messages' => [{ 'role' => 'user', 'content' => 'Who plays?' }],
                                             'fallbacks' => 'default')
    expect(sent.headers['Anthropic-Beta']).to include('server-side-fallback-2026-07-01')
  end

  it 'asks for a structured answer', :aggregate_failures do
    reply
    config = JSON.parse(sent.body)['output_config']

    expect(config).to include('effort' => 'medium')
    expect(config.dig('format', 'type')).to eq('json_schema')
    expect(config.dig('format', 'schema', 'required')).to eq(%w[reply formation lineup risks])
  end

  it 'leaves room for two calls before the question goes stale' do
    allow(Anthropic::Client).to receive(:new).and_call_original
    reply

    expect(Anthropic::Client).to have_received(:new).with(api_key: key, timeout: 90, max_retries: 0)
  end

  it 'does not retry a failed call', :aggregate_failures do
    stub_request(:post, endpoint).to_return(status: 500)

    expect { reply }.to raise_error(described_class::Error)
    expect(a_request(:post, endpoint)).to have_been_made.once
  end

  it 'authenticates with the key from credentials' do
    reply

    expect(sent.headers['Authorization']).to eq("Bearer #{key}")
  end

  context 'without a key in credentials' do
    let(:credentials_key) { nil }

    it 'takes it from the environment' do
      allow(ENV).to receive(:[]).with('ANTHROPIC_API_KEY').and_return('sk-env')
      reply

      expect(sent.headers['Authorization']).to eq('Bearer sk-env')
    end

    it 'fails without any key' do
      expect { reply }.to raise_error(described_class::Error, /key/)
    end
  end

  %w[refusal max_tokens].each do |reason|
    context "when the answer stops with #{reason}" do
      let(:stop_reason) { reason }

      it 'fails' do
        expect { reply }.to raise_error(described_class::Error, /#{reason}/)
      end

      it 'logs what was paid for nothing', :aggregate_failures do
        expect { reply }.to raise_error(described_class::Error)
        expect(question.assistant_calls.sole)
          .to have_attributes(stop_reason: reason, error: /#{reason}/, cost: BigDecimal('0.00108'))
      end
    end
  end

  context 'when the text is not JSON' do
    let(:content) { [{ type: 'text', text: 'Field Doe' }] }

    it 'fails' do
      expect { reply }.to raise_error(described_class::Error)
    end
  end

  context 'when there is no text' do
    let(:content) { [] }

    it 'fails' do
      expect { reply }.to raise_error(described_class::Error)
    end
  end

  context 'when an API error repeats the key' do
    before do
      stub_request(:post, endpoint)
        .to_return(status: 401, headers: { 'Content-Type' => 'application/json' },
                   body: { type: 'error', error: { type: 'authentication_error', message: "bad key #{key}" } }.to_json)
    end

    it 'fails without exposing it', :aggregate_failures do
      expect { reply }.to raise_error(described_class::Error) { |error| expect(error.message).not_to include(key) }
    end

    it 'logs the failure without the key or a cost', :aggregate_failures do
      expect { reply }.to raise_error(described_class::Error)
      expect(question.assistant_calls.sole).to have_attributes(cost: nil, model: nil, error: /\[FILTERED\]/)
      expect(question.assistant_calls.sole.error).not_to include(key)
    end

    # Rollbar reports the causes of an error as well
    it 'does not expose it in the cause', :aggregate_failures do
      expect { reply }.to raise_error(described_class::Error) { |error| expect(error.cause.inspect).not_to include(key) }
    end
  end
end
