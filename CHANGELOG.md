# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [0.1.1] - 2025-11-14

### Added
- 🔧 **Advanced code analysis** - Analyzes source code files from stacktraces
- 📝 **Log context integration** - Includes log context around errors
- 🌍 **Multilingual support** - Responses in Spanish (default) or English
- 🖥️ **Complete CLI** with advanced options:
  - `--with-code` for source code analysis
  - `--with-logs` for log context
  - `--language es/en` for response language
- 📊 **LogContextExtractor** - Temporal correlation of errors with logs
- 🔧 **CodeContextExtractor** - Deep analysis of source code from stacktraces
- 🏗️ **Enhanced ContextBuilder** - Integrated context with multilingual instructions
- ⚙️ **Advanced configuration** - Extended configuration options
- 🧪 **Comprehensive test suite** - 74 tests with 100% pass rate

### Changed
- 🎯 **Improved error analysis** - More detailed and structured AI responses
- 📖 **Enhanced documentation** - Complete README with all features
- 🔧 **Optimized dependencies** - Removed unnecessary dependencies (Rails, debug)

### Fixed
- 🐛 Various bug fixes and improvements
- 🔒 Security improvements in configuration handling

## [0.1.0] - 2025-10-01

### Added
- 🎉 **Initial release**
- 🔍 Basic log parsing for Rails applications
- 🤖 AI-powered error analysis
- 📊 Request context extraction
- 🎯 Error type filtering
- 🕐 Time-based filtering
- 🔴 Live analysis mode
- 🌐 Support for multiple AI providers (OpenAI, Anthropic, local models)
- 💎 Ruby/Rails focused analysis
- 📱 Simple CLI interface
- ⚙️ Flexible configuration via environment variables
- 🧪 RSpec test suite
- 📖 Complete documentation
- ⚖️ MIT License

[0.1.1]: https://github.com/YOUR_GITHUB_USERNAME/debug_ai/compare/v0.1.0...v0.1.1
[0.1.0]: https://github.com/YOUR_GITHUB_USERNAME/debug_ai/releases/tag/v0.1.0
