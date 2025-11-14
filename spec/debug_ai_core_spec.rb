# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DebugAI::Core do
  describe '.ask_ai' do
    let(:error_info) do
      {
        class: 'StandardError',
        message: 'Test error message',
        backtrace: ['line1.rb:10', 'line2.rb:20'],
        context: { ruby_version: '3.0.0', rails_env: 'test' }
      }
    end

    context 'with valid configuration' do
      before do
        stub_ai_api
      end

      it 'makes a successful API request' do
        response = DebugAI::Core.ask_ai(error_info)
        expect(response).to eq('This is a test AI response with debugging suggestions.')
        expect(WebMock).to have_requested(:post, 'http://localhost:3000/v1/chat/completions').once
      end

      it 'sends properly formatted request body' do
        DebugAI::Core.ask_ai(error_info)

        expect(WebMock).to have_requested(:post, 'http://localhost:3000/v1/chat/completions')
          .with(body: hash_including(
            'model' => 'test_model',
            'messages' => array_including(
              hash_including('role' => 'system'),
              hash_including('role' => 'user')
            )
          ))
      end

      it 'includes error details in the prompt' do
        DebugAI::Core.ask_ai(error_info)

        expect(WebMock).to have_requested(:post, 'http://localhost:3000/v1/chat/completions')
          .with(body: hash_including(
            'messages' => array_including(
              hash_including(
                'content' => /StandardError.*Test error message.*line1\.rb:10/m
              )
            )
          ))
      end

      it 'sets Authorization header when API key is present' do
        DebugAI.configure do |config|
          config.api_key = 'test_api_key'
        end

        DebugAI::Core.ask_ai(error_info)

        expect(WebMock).to have_requested(:post, 'http://localhost:3000/v1/chat/completions')
          .with(headers: { 'Authorization' => 'Bearer test_api_key' })
      end
    end

    context 'with invalid configuration' do
      before do
        DebugAI.configure do |config|
          config.api_url = ''
        end
      end

      it 'returns nil for invalid configuration' do
        response = DebugAI::Core.ask_ai(error_info)
        expect(response).to be_nil
        expect(WebMock).not_to have_requested(:post, /.+/)
      end
    end

    context 'when API returns error' do
      before do
        stub_request(:post, 'http://localhost:3000/v1/chat/completions')
          .to_return(status: 500, body: 'Internal Server Error')
      end

      it 'retries according to max_retries configuration' do
        DebugAI.configure do |config|
          config.max_retries = 2
        end

        response = DebugAI::Core.ask_ai(error_info)
        expect(response).to be_nil
        expect(WebMock).to have_requested(:post, 'http://localhost:3000/v1/chat/completions').times(3) # initial + 2 retries
      end
    end

    context 'when API returns different response formats' do
      it 'handles OpenAI-style responses' do
        response_body = {
          choices: [
            { message: { content: 'OpenAI style response' } }
          ]
        }.to_json

        stub_ai_api(response_body)
        response = DebugAI::Core.ask_ai(error_info)
        expect(response).to eq('OpenAI style response')
      end

      it 'handles alternative response format' do
        response_body = { response: 'Alternative response format' }.to_json
        stub_ai_api(response_body)
        response = DebugAI::Core.ask_ai(error_info)
        expect(response).to eq('Alternative response format')
      end

      it 'handles simple text format' do
        response_body = { text: 'Simple text response' }.to_json
        stub_ai_api(response_body)
        response = DebugAI::Core.ask_ai(error_info)
        expect(response).to eq('Simple text response')
      end

      it 'handles invalid JSON response' do
        stub_request(:post, 'http://localhost:3000/v1/chat/completions')
          .to_return(status: 200, body: 'Invalid JSON')

        response = DebugAI::Core.ask_ai(error_info)
        expect(response).to eq('Failed to parse AI response')
      end

      it 'handles unexpected response format' do
        response_body = { unexpected: 'format' }.to_json
        stub_ai_api(response_body)
        response = DebugAI::Core.ask_ai(error_info)
        expect(response).to eq('Unable to parse AI response')
      end
    end

    context 'with network timeout' do
      before do
        stub_request(:post, 'http://localhost:3000/v1/chat/completions')
          .to_timeout
      end

      it 'handles timeout gracefully' do
        response = DebugAI::Core.ask_ai(error_info)
        expect(response).to be_nil
      end
    end
  end
end
