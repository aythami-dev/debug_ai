# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DebugAI::ErrorExtractor do
  let(:extractor) { DebugAI::ErrorExtractor.new }

  describe '#extract_errors_from_log_data' do
    context 'with logs containing Ruby exceptions' do
      let(:log_data) do
        {
          requests: [{
            method: 'GET',
            path: '/users/123',
            status: 500,
            timestamp: '2024-01-15 10:30:00 +0000'
          }],
          queries: []
        }
      end

      let(:log_text) do
        <<~LOG
          NoMethodError (undefined method `email' for nil:NilClass):
            app/controllers/users_controller.rb:12:in `show'
            app/controllers/application_controller.rb:25:in `authenticate_user'
            actionpack (7.0.0) lib/action_controller/metal/basic_implicit_render.rb:6:in `send_action'
        LOG
      end

      it 'extracts error information from log text' do
        errors = extractor.extract_errors_from_log_data(log_data, log_text)
        expect(errors).not_to be_empty

        error = errors.first
        expect(error[:type]).to eq('NoMethodError')
        expect(error[:message]).to eq("undefined method `email' for nil:NilClass")
        expect(error[:backtrace]).to include('app/controllers/users_controller.rb:12:in `show\'')
        expect(error[:backtrace]).to include('app/controllers/application_controller.rb:25:in `authenticate_user\'')
      end

      it 'associates errors with request context' do
        errors = extractor.extract_errors_from_log_data(log_data, log_text)
        error = errors.first

        expect(error[:request_context]).to include(
          method: 'GET',
          path: '/users/123',
          status: 500
        )
      end
    end

    context 'with logs containing SQL errors' do
      let(:log_data) do
        {
          requests: [{
            method: 'POST',
            path: '/users',
            status: 500
          }],
          queries: [{
            sql: 'INSERT INTO users (name) VALUES (?)',
            duration: '5.2ms'
          }]
        }
      end

      let(:log_text) do
        <<~LOG
          ActiveRecord::NotNullViolation (PG::NotNullViolation: ERROR: null value in column "email" violates not-null constraint):
            app/models/user.rb:45:in `create'
            app/controllers/users_controller.rb:25:in `create'
        LOG
      end

      it 'extracts database-related errors' do
        errors = extractor.extract_errors_from_log_data(log_data, log_text)
        expect(errors).not_to be_empty

        error = errors.first
        expect(error[:type]).to eq('ActiveRecord::NotNullViolation')
        expect(error[:message]).to include('null value in column "email"')
      end

      it 'includes related SQL queries in context' do
        errors = extractor.extract_errors_from_log_data(log_data, log_text)
        error = errors.first

        expect(error[:sql_context]).to include(
          queries: array_including(
            hash_including(sql: 'INSERT INTO users (name) VALUES (?)')
          )
        )
      end
    end

    context 'with logs without errors' do
      let(:log_data) do
        {
          requests: [{
            method: 'GET',
            path: '/health',
            status: 200
          }],
          queries: []
        }
      end

      let(:log_text) { 'Completed 200 OK in 5ms' }

      it 'returns empty array when no errors are found' do
        errors = extractor.extract_errors_from_log_data(log_data, log_text)
        expect(errors).to be_empty
      end
    end

    context 'with multiple errors in same log' do
      let(:log_data) do
        {
          requests: [{
            method: 'GET',
            path: '/complex',
            status: 500
          }],
          queries: []
        }
      end

      let(:log_text) do
        <<~LOG
          NoMethodError (undefined method `name' for nil:NilClass):
            app/models/user.rb:45:in `full_name'

          ArgumentError (wrong number of arguments (given 1, expected 0)):
            app/services/user_service.rb:12:in `process'
        LOG
      end

      it 'extracts multiple errors from the same log entry' do
        errors = extractor.extract_errors_from_log_data(log_data, log_text)
        expect(errors.size).to eq(2)

        expect(errors[0][:type]).to eq('NoMethodError')
        expect(errors[1][:type]).to eq('ArgumentError')
      end
    end
  end
end
