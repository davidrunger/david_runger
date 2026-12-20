RSpec.describe 'Requests for formats without templates' do
  it 'responds with 406 and reports missing templates at info under one Rollbar error' do
    allow(Rails.error).to receive(:report).and_call_original

    headers = { 'Accept' => 'application/json, text/plain, */*' }

    get('/emoji-picker', headers:)
    expect(response).to have_http_status(:not_acceptable)

    get('/login', headers:)
    expect(response).to have_http_status(:not_acceptable)

    expect(Rails.error).to have_received(:report).twice.with(
      have_attributes(
        class: ApplicationController::MissingTemplateError,
        message: 'A requested template is unavailable',
      ),
      severity: :info,
      context: hash_including(request_format: 'application/json'),
    )
  end
end
