RSpec.describe McpTools::DraftSchema do
  it 'requires every argument of a draft' do
    expect(described_class::REQUIRED).to eq(%w[team_id tour_id module main bench])
  end

  it 'asks for exactly eleven main players' do
    expect(described_class::PROPERTIES[:main]).to include(type: 'array', items: { type: 'integer' }, minItems: 11, maxItems: 11)
  end

  it 'renames module and drops unknown arguments' do
    arguments = { team_id: 1, tour_id: 2, module: '3-4-3', main: [3], bench: [4], extra: true }

    expect(described_class.attributes(arguments))
      .to eq(team_id: 1, tour_id: 2, module_name: '3-4-3', main: [3], bench: [4])
  end
end
