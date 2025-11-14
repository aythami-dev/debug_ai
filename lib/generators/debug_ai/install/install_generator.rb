# frozen_string_literal: true

require 'rails/generators'

module DebugAi
  module Generators
    class InstallGenerator < Rails::Generators::Base
      desc 'Creates DebugAI initializer and configuration files'

      def self.source_root
        @source_root ||= File.expand_path('templates', __dir__)
      end

      def copy_initializer
        template 'debug_ai.rb', 'config/initializers/debug_ai.rb'
      end

      def copy_env_example
        template 'debug_ai.env.example', '.env.debug_ai.example'
      end

      def show_readme
        readme 'INSTALL.txt' if behavior == :invoke
      end

      private

      def file_name
        'debug_ai'
      end
    end
  end
end
