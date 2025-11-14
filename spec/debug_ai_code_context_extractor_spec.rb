# frozen_string_literal: true

require 'spec_helper'
require 'tmpdir'
require 'tempfile'

RSpec.describe DebugAI::CodeContextExtractor do
  let(:temp_dir) { Dir.mktmpdir }
  let(:extractor) { described_class.new(project_root: temp_dir) }

  let(:sample_controller_code) do
    <<~RUBY
      class UsersController < ApplicationController
        before_action :authenticate_user

        def show
          @user = User.find(params[:id])

          # Esta línea causará el error si @user es nil
          puts @user.email
        end

        private

        def authenticate_user
          # Lógica de autenticación
        end
      end
    RUBY
  end

  let(:sample_model_code) do
    <<~'RUBY'
      class User < ApplicationRecord
        validates :email, presence: true

        def full_name
          "#{first_name} #{last_name}"
        end
      end
    RUBY
  end

  before do
    # Crear estructura de directorios
    FileUtils.mkdir_p(File.join(temp_dir, 'app', 'controllers'))
    FileUtils.mkdir_p(File.join(temp_dir, 'app', 'models'))

    # Crear archivos de ejemplo
    File.write(
      File.join(temp_dir, 'app', 'controllers', 'users_controller.rb'),
      sample_controller_code
    )
    File.write(
      File.join(temp_dir, 'app', 'models', 'user.rb'),
      sample_model_code
    )
  end

  after do
    FileUtils.rm_rf(temp_dir)
  end

  describe '#extract_file_context' do
    let(:file_path) { 'app/controllers/users_controller.rb' }
    let(:error_line) { 8 }
    let(:method_name) { 'show' }

    it 'extrae contexto de archivo con línea de error' do
      context = extractor.extract_file_context(file_path, error_line, method_name)

      expect(context).not_to be_nil
      expect(context).to include(:file_path, :full_path, :total_lines, :file_type)
      expect(context[:file_type]).to eq('Ruby')
      expect(context[:error_line_number]).to eq(8)
    end

    it 'incluye líneas de contexto alrededor del error' do
      context = extractor.extract_file_context(file_path, error_line, method_name)

      expect(context[:context_lines]).to be_an(Array)
      expect(context[:context_lines]).not_to be_empty

      error_line_info = context[:context_lines].find { |line| line[:is_error_line] }
      expect(error_line_info).not_to be_nil
      expect(error_line_info[:content]).to include('@user.email')
    end

    it 'analiza el contexto del error' do
      context = extractor.extract_file_context(file_path, error_line, method_name)

      expect(context[:code_analysis]).to be_a(Hash)
      analysis = context[:code_analysis]

      expect(analysis[:variables_in_line]).to include('user')
      expect(analysis[:method_calls]).to include('email')
    end

    it 'encuentra la definición del método' do
      context = extractor.extract_file_context(file_path, error_line, method_name)

      expect(context[:method_context]).not_to be_nil
      method_context = context[:method_context]

      expect(method_context[:definition_line]).to eq(4)
      expect(method_context[:full_method]).to be_an(Array)
      expect(method_context[:full_method].join).to include('def show')
    end
  end

  describe '#extract_code_context_from_stacktrace' do
    let(:stacktrace_lines) do
      [
        'app/controllers/users_controller.rb:8:in `show\'',
        'app/controllers/application_controller.rb:25:in `authenticate_user\'',
        'actionpack (7.0.0) lib/action_controller/metal/basic_implicit_render.rb:6:in `send_action\''
      ]
    end

    it 'extrae contexto de múltiples archivos del stacktrace' do
      context = extractor.extract_code_context_from_stacktrace(stacktrace_lines)

      expect(context).to be_a(Hash)
      expect(context).to include('app/controllers/users_controller.rb')

      controller_context = context['app/controllers/users_controller.rb']
      expect(controller_context).to include(:error_line_number, :context_lines)
    end

    it 'parsea correctamente líneas de stacktrace' do
      context = extractor.extract_code_context_from_stacktrace(stacktrace_lines)

      controller_context = context['app/controllers/users_controller.rb']
      expect(controller_context[:error_line_number]).to eq(8)

      error_line = controller_context[:context_lines].find { |line| line[:is_error_line] }
      expect(error_line[:content]).to include('@user.email')
    end
  end

  describe '#find_related_files' do
    let(:controller_path) { 'app/controllers/users_controller.rb' }

    it 'encuentra archivos relacionados para un controlador' do
      related = extractor.find_related_files(controller_path)

      expect(related).to be_a(Hash)
      expect(related).to include(:model)

      expect(related[:model]).not_to be_nil
      expect(related[:model][:file_path]).to eq('app/models/user.rb')
    end
  end

  describe '#analyze_file_dependencies' do
    let(:file_with_deps) do
      <<~RUBY
        require 'json'
        require_relative './other_file'

        class TestClass
          include SomeModule
          extend AnotherModule
        end
      RUBY
    end

    before do
      File.write(File.join(temp_dir, 'test_deps.rb'), file_with_deps)
    end

    it 'analiza dependencias del archivo' do
      deps = extractor.analyze_file_dependencies('test_deps.rb')

      expect(deps).to include(:requires, :includes, :extends)
      expect(deps[:requires]).to include('json', './other_file')
      expect(deps[:includes]).to include('SomeModule')
      expect(deps[:extends]).to include('AnotherModule')
    end
  end

  describe 'manejo de errores' do
    context 'cuando el archivo no existe' do
      it 'retorna información de error' do
        context = extractor.extract_file_context('archivo_inexistente.rb')

        expect(context).to include(:error, :exists)
        expect(context[:exists]).to be false
        expect(context[:error]).to include('No se pudo leer el archivo')
      end
    end
  end

  describe 'análisis de estructura de archivos' do
    let(:complex_file) do
      <<~RUBY
        # TODO: Refactorizar este archivo
        module TestModule
          class ComplexClass
            def method_one
              # Implementación
            end

            def method_two
              # FIXME: Esta función tiene un bug
            end

            private

            def private_method
              # Método privado
            end
          end
        end
      RUBY
    end

    before do
      File.write(File.join(temp_dir, 'complex_file.rb'), complex_file)
    end

    it 'extrae estructura completa del archivo' do
      context = extractor.extract_file_context('complex_file.rb')

      expect(context[:file_summary]).to include(:classes, :modules, :methods, :important_lines)

      summary = context[:file_summary]
      expect(summary[:modules]).not_to be_empty
      expect(summary[:classes]).not_to be_empty
      expect(summary[:methods].count).to eq(3)
      expect(summary[:important_lines]).not_to be_empty
    end
  end

  describe 'detección de tipo de archivo' do
    it 'detecta correctamente tipos de archivo Ruby' do
      context = extractor.extract_file_context('app/models/user.rb')
      expect(context[:file_type]).to eq('Ruby')
    end
  end
end