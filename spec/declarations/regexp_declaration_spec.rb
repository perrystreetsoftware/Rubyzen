require 'spec_helper'

RSpec.describe Rubyzen::Declarations::RegexpDeclaration do
  describe '#pattern' do
    it 'returns the text between the delimiters for slash literals' do
      file = parse_ruby(<<~'RUBY')
        PATTERN = /^abc$/i
        x = 1
      RUBY

      expect(file.regexps.first.pattern).to eq('^abc$')
    end

    it 'returns the text between the delimiters for %r literals' do
      file = parse_ruby(<<~'RUBY')
        PATTERN = %r{\Ahttps?://\z}
        x = 1
      RUBY

      expect(file.regexps.first.pattern).to eq('\Ahttps?://\z')
    end

    it 'keeps escapes and character classes verbatim' do
      file = parse_ruby(<<~'RUBY')
        PATTERN = /\^[^a-z]\$/
        x = 1
      RUBY

      expect(file.regexps.first.pattern).to eq('\^[^a-z]\$')
    end

    it 'leaves interpolated segments out' do
      file = parse_ruby(<<~'RUBY')
        PATTERN = /^(#{OPTIONS.join('|')})$/
        x = 1
      RUBY

      expect(file.regexps.first.pattern).to eq('^()$')
    end
  end

  describe '#options' do
    it 'returns the option flags' do
      file = parse_ruby(<<~'RUBY')
        PATTERN = /abc/ix
        x = 1
      RUBY

      expect(file.regexps.first.options).to eq(%i[i x])
    end

    it 'returns an empty array without flags' do
      file = parse_ruby(<<~'RUBY')
        PATTERN = /abc/
        x = 1
      RUBY

      expect(file.regexps.first.options).to eq([])
    end
  end

  describe '#name' do
    it 'returns the full literal source' do
      file = parse_ruby(<<~'RUBY')
        PATTERN = /abc/i
        x = 1
      RUBY

      expect(file.regexps.first.name).to eq('/abc/i')
    end
  end

  describe 'providers' do
    it 'returns the file path, line and class name' do
      file = parse_ruby(<<~'RUBY', file_path: 'app/validators/zone.rb')
        class Zone
          PATTERN = /abc/
          x = 1
        end
      RUBY

      regexp = file.classes.first.regexps.first
      expect(regexp.file_path).to eq('app/validators/zone.rb')
      expect(regexp.line).to eq(2)
      expect(regexp.class_name).to eq('Zone')
    end
  end
end
