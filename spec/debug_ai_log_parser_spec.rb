# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DebugAI::LogParser do
  let(:parser) { DebugAI::LogParser.new }

  describe '#parse_text' do
    context 'with Rails logs containing errors' do
      let(:rails_log) do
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
        LOG
      end

      it 'extracts request information' do
        result = parser.parse_text(rails_log)
        expect(result[:requests]).not_to be_empty

        request = result[:requests].first
        expect(request[:method]).to eq('GET')
        expect(request[:path]).to eq('/users/123')
        expect(request[:ip]).to eq('127.0.0.1')
        expect(request[:timestamp]).to eq('2024-01-15 10:30:00 +0000')
        expect(request[:controller]).to eq('UsersController#show')
        expect(request[:status]).to eq(500)
      end

      it 'extracts database queries' do
        result = parser.parse_text(rails_log)
        expect(result[:queries]).not_to be_empty

        query = result[:queries].first
        expect(query[:duration]).to eq('1.2ms')
        expect(query[:sql]).to include('SELECT "users".* FROM "users"')
      end

      it 'extracts parameters' do
        result = parser.parse_text(rails_log)
        request = result[:requests].first
        expect(request[:parameters]).to eq({ 'id' => '123' })
      end
    end

    context 'with logs without errors' do
      let(:clean_log) do
        <<~LOG
          Started GET "/health" for 127.0.0.1 at 2024-01-15 10:30:00 +0000
          Processing by HealthController#check as HTML
          Completed 200 OK in 5ms
        LOG
      end

      it 'parses successfully without errors' do
        result = parser.parse_text(clean_log)
        expect(result[:requests]).not_to be_empty
        expect(result[:queries]).to be_empty

        request = result[:requests].first
        expect(request[:status]).to eq(200)
      end
    end

    context 'with malformed log entries' do
      let(:malformed_log) { 'This is not a valid Rails log entry' }

      it 'handles gracefully and returns empty results' do
        result = parser.parse_text(malformed_log)
        expect(result[:requests]).to be_empty
        expect(result[:queries]).to be_empty
      end
    end
  end
end
