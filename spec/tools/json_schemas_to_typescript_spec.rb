require 'tmpdir'

RSpec.describe JsonSchemasToTypescript do
  describe '.generate_types_files' do
    subject(:generate_types_files) do
      described_class.send(:generate_types_files, schema_paths)
    end

    let(:schema_paths) { %w[first_schema.json second_schema.json] }
    let(:first_types_path) { 'FirstSchema.ts' }
    let(:second_types_path) { 'SecondSchema.ts' }

    before do
      allow(described_class).to receive(:types_path).and_return(
        first_types_path,
        second_types_path,
      )
    end

    it 'generates every TypeScript file in one Node process' do
      allow(described_class).to receive(:system).with(
        'node',
        Rails.root.join('tools/json_schemas_to_typescript.mjs').to_s,
        schema_paths.first,
        first_types_path,
        schema_paths.second,
        second_types_path,
        exception: true,
      )

      generate_types_files

      expect(described_class).to have_received(:system).once.with(
        'node',
        Rails.root.join('tools/json_schemas_to_typescript.mjs').to_s,
        schema_paths.first,
        first_types_path,
        schema_paths.second,
        second_types_path,
        exception: true,
      )
    end

    context 'when there are no schemas to generate' do
      let(:schema_paths) { [] }

      it 'does not start a Node process' do
        allow(described_class).to receive(:system)

        generate_types_files

        expect(described_class).not_to have_received(:system)
      end
    end
  end
end
