# frozen_string_literal: true

require 'spec_helper'
require 'tempfile'

RSpec.describe DebugAI::ContextBuilder do
  let(:builder) { DebugAI::ContextBuilder.new }

  # Configuración previa para tests
  before do
    # Configurar para no incluir contexto externo en tests básicos
    allow(DebugAI.configuration).to receive(:include_log_context).and_return(false)
    allow(DebugAI.configuration).to receive(:include_code_context).and_return(false)
    allow(DebugAI.configuration).to receive(:response_language).and_return('español')
  end

  describe '#build_context' do
    context 'with error containing stack trace' do
      let(:errors) do
        [{
          type: 'NoMethodError',
          message: "undefined method `email' for nil:NilClass",
          backtrace: [
            'app/controllers/users_controller.rb:12:in `show\'',
            'app/controllers/application_controller.rb:25:in `authenticate_user\'',
            'actionpack (7.0.0) lib/action_controller/metal/basic_implicit_render.rb:6:in `send_action\''
          ],
          request_context: {
            method: 'GET',
            path: '/users/123',
            status: 500,
            timestamp: '2024-01-15 10:30:00 +0000',
            parameters: { 'id' => '123' }
          }
        }]
      end

      it 'construye contexto integral en español para análisis de IA' do
        context = builder.build_context(errors)

        expect(context).to include('🔍 SOLICITUD DE ANÁLISIS DE ERROR')
        expect(context).to include('RESPONDE SIEMPRE EN ESPAÑOL')
        expect(context).to include('NoMethodError')
        expect(context).to include("undefined method `email' for nil:NilClass")
        expect(context).to include('GET /users/123')
        expect(context).to include('500 Internal Server Error')
        expect(context).to include('Parámetros: {"id"=>"123"}')
      end

      it 'incluye análisis jerárquico del stack trace en español' do
        context = builder.build_context(errors)

        expect(context).to include('📍 ANÁLISIS DEL STACK TRACE CON CÓDIGO')
        expect(context).to include('Nivel 1 (Punto de Entrada)')
        expect(context).to include('Nivel 2 (Propagación)')
        expect(context).to include('Nivel 3 (Framework)')
        expect(context).to include('app/controllers/users_controller.rb:12')
        expect(context).to include('app/controllers/application_controller.rb:25')
      end

      it 'incluye instrucciones educativas estructuradas para la IA' do
        context = builder.build_context(errors)

        expect(context).to include('🤖 SOLICITUD DE ANÁLISIS COMPLETO')
        expect(context).to include('🔍 **ANÁLISIS DEL PROBLEMA:**')
        expect(context).to include('🎯 **LOCALIZACIÓN EXACTA:**')
        expect(context).to include('💡 **SOLUCIÓN PRÁCTICA:**')
        expect(context).to include('Identifica claramente cuál es el problema principal')
        expect(context).to include('Código corregido específico')
      end
    end

    context 'con error que incluye contexto SQL' do
      let(:errors) do
        [{
          type: 'ActiveRecord::NotNullViolation',
          message: 'null value in column "email" violates not-null constraint',
          backtrace: [
            'app/models/user.rb:45:in `create\'',
            'app/controllers/users_controller.rb:25:in `create\''
          ],
          sql_context: {
            queries: [{
              sql: 'INSERT INTO users (name, created_at) VALUES (?, ?)',
              duration: '5.2ms'
            }]
          },
          request_context: {
            method: 'POST',
            path: '/users',
            status: 500
          }
        }]
      end

      it 'incluye contexto de base de datos en el análisis' do
        context = builder.build_context(errors)

        expect(context).to include('💾 CONTEXTO DE BASE DE DATOS')
        expect(context).to include('ActiveRecord::NotNullViolation')
        expect(context).to include('INSERT INTO users')
        expect(context).to include('null value in column "email"')
      end

      it 'incluye detalles de consultas SQL' do
        context = builder.build_context(errors)

        expect(context).to include('Query SQL: INSERT INTO users (name, created_at) VALUES (?, ?)')
        expect(context).to include('Duración: 5.2ms')
      end
    end

    context 'sin errores' do
      it 'maneja lista vacía de errores' do
        context = builder.build_context([])
        expect(context).to eq('No hay errores para analizar')
      end
    end

    context 'con múltiples errores' do
      let(:multiple_errors) do
        [
          {
            type: 'NoMethodError',
            message: "undefined method `email' for nil:NilClass",
            backtrace: ['app/controllers/users_controller.rb:12:in `show\'']
          },
          {
            type: 'ActiveRecord::RecordNotFound',
            message: "Couldn't find User with 'id'=123",
            backtrace: ['app/models/user.rb:45:in `find\'']
          }
        ]
      end

      it 'construye contexto para múltiples errores relacionados' do
        context = builder.build_context(multiple_errors)

        expect(context).to include('📊 MÚLTIPLES ERRORES DETECTADOS')
        expect(context).to include('Error 1: NoMethodError')
        expect(context).to include('Error 2: ActiveRecord::RecordNotFound')
        expect(context).to include('pueden estar relacionados')
        expect(context).to include('🤖 SOLICITUD DE ANÁLISIS DE ERRORES MÚLTIPLES')
      end
    end
  end

  describe '#format_for_ai' do
    let(:error_data) do
      {
        type: 'ArgumentError',
        message: 'wrong number of arguments',
        backtrace: ['app/helpers/user_helper.rb:5:in `format_name\''],
        request_context: {
          method: 'POST',
          path: '/users',
          status: 500
        }
      }
    end

    it 'formatea datos de error individual para consumo de IA' do
      formatted = builder.format_for_ai(error_data)

      expect(formatted).to be_a(String)
      expect(formatted).to include('ArgumentError')
      expect(formatted).to include('wrong number of arguments')
      expect(formatted).to include('POST /users')
    end
  end

    context 'con contexto de logs habilitado' do
    let(:mock_log_extractor) { instance_double(DebugAI::LogContextExtractor) }
    let(:log_context) do
      {
        'application.log' => {
          related_requests: [
            { method: 'GET', path: '/users/123', status: 500, timestamp: '2024-01-15 10:30:00' }
          ],
          performance_metrics: { avg_response_time: '45ms' }
        }
      }
    end

    before do
      allow(DebugAI.configuration).to receive(:include_log_context).and_return(true)
      allow(DebugAI::LogContextExtractor).to receive(:new).and_return(mock_log_extractor)
      allow(mock_log_extractor).to receive(:extract_context_for_error).and_return(log_context)
    end

    it 'incluye contexto de logs en el análisis' do
      errors = [{
        type: 'TestError',
        message: 'Test message',
        backtrace: ['test.rb:1']
      }]

      context = builder.build_context(errors)

      expect(context).to include('📋 CONTEXTO RELEVANTE DE LOGS')
      expect(context).to include('application.log')
      expect(context).to include('🌐 Peticiones relacionadas')
      expect(context).to include('📊 Métricas de rendimiento')
    end
  end

  context 'con contexto de código habilitado' do
    let(:mock_code_extractor) { instance_double(DebugAI::CodeContextExtractor) }
    let(:file_context) do
      {
        file_path: 'app/controllers/users_controller.rb',
        error_line_number: 12,
        context_lines: [
          { line_number: 11, content: 'def show', is_error_line: false },
          { line_number: 12, content: '@user.email', is_error_line: true }
        ],
        code_analysis: {
          variables_in_line: ['user'],
          method_calls: ['email']
        }
      }
    end

    before do
      allow(DebugAI.configuration).to receive(:include_code_context).and_return(true)
      allow(DebugAI::CodeContextExtractor).to receive(:new).and_return(mock_code_extractor)
      allow(mock_code_extractor).to receive(:extract_file_context).and_return(file_context)
      allow(mock_code_extractor).to receive(:find_related_files).and_return({})
    end

    it 'incluye contexto de código en el stack trace' do
      errors = [{
        type: 'NoMethodError',
        message: 'undefined method email',
        backtrace: ['app/controllers/users_controller.rb:12:in `show\'']
      }]

      context = builder.build_context(errors)

      expect(context).to include('📄 CÓDIGO EN app/controllers/users_controller.rb')
      expect(context).to include('➤ 12: @user.email')
      expect(context).to include('🔍 Variables en línea: user')
      expect(context).to include('🔗 Llamadas a métodos: email')
    end
  end

  describe 'configuración de idioma' do
    context 'cuando se configura inglés' do
      before do
        allow(DebugAI.configuration).to receive(:response_language).and_return('english')
      end

      it 'incluye instrucciones en inglés' do
        errors = [{ type: 'TestError', message: 'Test', backtrace: [] }]
        context = builder.build_context(errors)

        expect(context).to include('ALWAYS RESPOND IN ENGLISH')
        expect(context).to include('PROBLEM ANALYSIS')
      end
    end
  end
end
