# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DebugAI do
  it 'has a version number' do
    expect(DebugAI::VERSION).not_to be nil
  end

  describe '.configure' do
    it 'allows configuration of the gem' do
      DebugAI.configure do |config|
        config.api_url = 'https://custom.api.com'
        config.model = 'custom-model'
        config.verbose = true
      end

      expect(DebugAI.configuration.api_url).to eq('https://custom.api.com')
      expect(DebugAI.configuration.model).to eq('custom-model')
      expect(DebugAI.configuration.verbose).to be true
    end
  end

  describe '.analyze_log' do
    let(:sample_log) do
      <<~LOG
        Started GET "/users/123" for 127.0.0.1 at 2024-01-15 10:30:00 +0000
        Processing by UsersController#show as HTML
          Parameters: {"id"=>"123"}
          User Load (1.2ms)  SELECT "users".* FROM "users" WHERE "users"."id" = ? LIMIT ?  [["id", 123], ["LIMIT", 1]]
        Completed 500 Internal Server Error in 45ms (ActiveRecord: 1.2ms | Allocations: 1234)

        NoMethodError (undefined method `email' for nil:NilClass):
          app/controllers/users_controller.rb:12:in `show'
          app/controllers/application_controller.rb:25:in `authenticate_user'
          actionpack (7.0.0) lib/action_controller/metal/basic_implicit_render.rb:6:in `send_action'
          actionpack (7.0.0) lib/action_controller/metal/implicit_render.rb:21:in `default_render'
      LOG
    end

    context 'with valid log containing errors' do
      before do
        stub_ai_api
      end

      it 'analyzes the log and returns AI response' do
        response = DebugAI.analyze_log(sample_log)
        expect(response).to be_an(Array)
        expect(response.first[:ai_analysis]).to eq('This is a test AI response with debugging suggestions.')
        expect(WebMock).to have_requested(:post, 'http://localhost:3000/v1/chat/completions').once
      end

      it 'extracts error information from the log' do
        allow(DebugAI::Core).to receive(:ask_ai).and_call_original
        DebugAI.analyze_log(sample_log)

        expect(DebugAI::Core).to have_received(:ask_ai).with(
          a_string_including('NoMethodError').and(including('undefined method `email\' for nil:NilClass'))
        )
      end
    end

    context 'with log without errors' do
      let(:clean_log) do
        <<~LOG
          Started GET "/users" for 127.0.0.1 at 2024-01-15 10:30:00 +0000
          Processing by UsersController#index as HTML
          User Load (1.2ms)  SELECT "users".* FROM "users"
          Completed 200 OK in 45ms (ActiveRecord: 1.2ms | Allocations: 1234)
        LOG
      end

      it 'returns message indicating no errors found' do
        response = DebugAI.analyze_log(clean_log)
        expect(response).to include('No errors found in the log')
        expect(WebMock).not_to have_requested(:post, 'http://localhost:3000/v1/chat/completions')
      end
    end

    context 'with invalid configuration' do
      before do
        DebugAI.configure { |config| config.api_url = nil }
      end

      it 'returns error message' do
        response = DebugAI.analyze_log(sample_log)
        expect(response).to include('Error: Invalid configuration')
      end
    end
  end

  describe '.analyze_error_text' do
    let(:error_text) do
      <<~ERROR
        NoMethodError (undefined method `name' for nil:NilClass):
          app/models/user.rb:45:in `full_name'
          app/controllers/users_controller.rb:12:in `show'
          app/controllers/application_controller.rb:25:in `authenticate_user'
      ERROR
    end

    context 'with valid error text' do
      before do
        stub_ai_api
      end

      it 'analyzes the error and returns AI response' do
        response = DebugAI.analyze_error_text(error_text)
        expect(response).to eq('This is a test AI response with debugging suggestions.')
        expect(WebMock).to have_requested(:post, 'http://localhost:3000/v1/chat/completions').once
      end

      it 'sends error text for analysis' do
        allow(DebugAI::Core).to receive(:ask_ai).and_call_original
        DebugAI.analyze_error_text(error_text)

        expect(DebugAI::Core).to have_received(:ask_ai).with(
          a_string_including('NoMethodError').and(including('undefined method `name\' for nil:NilClass'))
        )
      end
    end

    context 'with empty error text' do
      it 'returns appropriate message' do
        response = DebugAI.analyze_error_text('')
        expect(response).to include('No error information provided')
      end
    end

    context 'when AI API fails' do
      before do
        stub_request(:post, 'http://localhost:3000/v1/chat/completions')
          .to_return(status: 500, body: 'Internal Server Error')
      end

      it 'handles API errors gracefully' do
        response = DebugAI.analyze_error_text(error_text)
        expect(response).to include('Failed to get AI analysis')
      end
    end
  end
end
