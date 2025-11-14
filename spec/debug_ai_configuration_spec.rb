# frozen_string_literal: true

require 'spec_helper'

RSpec.describe DebugAI::Configuration do
  let(:config) { DebugAI::Configuration.new }

  describe '#initialize' do
    it 'sets default values' do
      expect(config.api_url).to eq('http://localhost:1234/v1/chat/completions')
      expect(config.model).to eq('local-model')
      expect(config.timeout).to eq(30)
      expect(config.max_retries).to eq(3)
      expect(config.verbose).to be false
    end

    context 'with environment variables' do
      before do
        ENV['DEBUG_AI_API_URL'] = 'https://custom.api.com'
        ENV['DEBUG_AI_API_KEY'] = 'custom_key'
        ENV['DEBUG_AI_MODEL'] = 'custom-model'
        ENV['DEBUG_AI_TIMEOUT'] = '60'
        ENV['DEBUG_AI_MAX_RETRIES'] = '5'
        ENV['DEBUG_AI_VERBOSE'] = 'true'
      end

      after do
        %w[
          DEBUG_AI_API_URL DEBUG_AI_API_KEY DEBUG_AI_MODEL
          DEBUG_AI_TIMEOUT DEBUG_AI_MAX_RETRIES DEBUG_AI_VERBOSE
        ].each { |key| ENV.delete(key) }
      end

      it 'reads values from environment variables' do
        config = DebugAI::Configuration.new

        expect(config.api_url).to eq('https://custom.api.com')
        expect(config.api_key).to eq('custom_key')
        expect(config.model).to eq('custom-model')
        expect(config.timeout).to eq(60)
        expect(config.max_retries).to eq(5)
        expect(config.verbose).to be true
      end
    end
  end

  describe '#api_key_required?' do
    context 'when API URL is localhost' do
      before { config.api_url = 'http://localhost:1234/v1/chat/completions' }

      it 'returns false' do
        expect(config.api_key_required?).to be false
      end
    end

    context 'when API URL is 127.0.0.1' do
      before { config.api_url = 'http://127.0.0.1:1234/v1/chat/completions' }

      it 'returns false' do
        expect(config.api_key_required?).to be false
      end
    end

    context 'when API URL is remote' do
      before { config.api_url = 'https://api.openai.com/v1/chat/completions' }

      it 'returns true' do
        expect(config.api_key_required?).to be true
      end
    end
  end

  describe '#valid?' do
    context 'with valid local configuration' do
      before do
        config.api_url = 'http://localhost:1234/v1/chat/completions'
        config.model = 'local-model'
      end

      it 'returns true' do
        expect(config.valid?).to be true
      end
    end

    context 'with valid remote configuration' do
      before do
        config.api_url = 'https://api.openai.com/v1/chat/completions'
        config.api_key = 'valid_key'
        config.model = 'gpt-4'
      end

      it 'returns true' do
        expect(config.valid?).to be true
      end
    end

    context 'with missing API URL' do
      before do
        config.api_url = nil
        config.model = 'test-model'
      end

      it 'returns false' do
        expect(config.valid?).to be false
      end
    end

    context 'with empty API URL' do
      before do
        config.api_url = ''
        config.model = 'test-model'
      end

      it 'returns false' do
        expect(config.valid?).to be false
      end
    end

    context 'with missing model' do
      before do
        config.api_url = 'http://localhost:1234'
        config.model = nil
      end

      it 'returns false' do
        expect(config.valid?).to be false
      end
    end

    context 'with remote API but missing API key' do
      before do
        config.api_url = 'https://api.openai.com/v1/chat/completions'
        config.api_key = nil
        config.model = 'gpt-4'
      end

      it 'returns false' do
        expect(config.valid?).to be false
      end
    end

    context 'with remote API but empty API key' do
      before do
        config.api_url = 'https://api.openai.com/v1/chat/completions'
        config.api_key = ''
        config.model = 'gpt-4'
      end

      it 'returns false' do
        expect(config.valid?).to be false
      end
    end
  end
end
